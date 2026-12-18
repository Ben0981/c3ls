module analyzer::sema::query;
import analyzer, std::collections::list, std::collections::fixedlist;

<*
 Generic parameters and the types bound to them.
*>
struct GenericBinding
{
	Type*[] params;
	Type*[] args;
}

<*
 Module `decl` is declared in.
*>
fn String module_of(AnalyzerContext* context, Node* decl)
{
	SourceFile*? sf = source_file::file_of(context, decl);
	if (catch sf) return "";
	return get_module_name_at_location(sf, decl.range.start);
}

<*
 `module::name` of the declaration `decl`.
*>
fn String qualified_name(AnalyzerContext* context, Node* decl)
{
	Ident*? name = cursor::decl_name(decl);
	if (catch name) return "";
	return string::tformat("%s::%s", module_of(context, decl), name.text);
}

<*
 Who declares the generic parameters `generics` that `decl` uses: `decl` itself or its module.
*>
fn String generics_owner(AnalyzerContext* context, Node* decl, GenericDecl* generics) @local
{
	if (try own = generics_of(decl) && own == generics) return qualified_name(context, decl);
	return module_of(context, decl);
}

<*
 The generic parameters of `decl` as types; none when it is not generic.
*>
fn Type*[] generic_param_types(AnalyzerContext* context, Node* decl)
{
	GenericDecl*? generics = generic_params(context, decl);
	if (catch generics) return {};
	String owner = generics_owner(context, decl, generics);
	List{Type*} params;
	params.tinit();
	foreach (p : generics.params)
	{
		if (p && p.kind != ERROR) params.push(context.lookup.generic_param(owner, generic_param_name(p)));
	}
	return params.array_view();
}

<*
 The generic parameters of the instance `t` bound to its arguments.
 @param [&in] t
*>
fn GenericBinding binding_of(AnalyzerContext* context, Type* t)
{
	if (t.kind != TYPE_NAMED || !t.args.len) return {};
	Node*? decl = decl_of(context, t);
	if (catch decl) return {};
	return { generic_param_types(context, decl), t.args };
}

<*
 `t` with the parameters of `binding` replaced by their arguments.
*>
fn Type* substitute(AnalyzerContext* context, Type* t, GenericBinding binding)
{
	if (!t || !binding.params.len) return t;
	Lookup* lookup = &context.lookup;
	switch (t.kind)
	{
		case TYPE_GENERIC_PARAM:
			foreach (i, p : binding.params)
			{
				if (p == t) return i < binding.args.len ? binding.args[i] : t;
			}
			return t;
		case TYPE_POINTER:  return lookup.pointer_to(substitute(context, t.inner, binding));
		case TYPE_SLICE:    return lookup.slice_of(substitute(context, t.inner, binding));
		case TYPE_OPTIONAL: return lookup.optional_of(substitute(context, t.inner, binding));
		case TYPE_ARRAY:    return lookup.array_of(substitute(context, t.inner, binding), t.len);
		case TYPE_VECTOR:   return lookup.vector_of(substitute(context, t.inner, binding), t.len);
		case TYPE_NAMED:
			if (!t.args.len) return t;
			return lookup.instance(t.inner, substitute_all(context, t.args, binding));
		case TYPE_FUNCTION:
			return lookup.function(substitute(context, t.inner, binding), substitute_all(context, t.args, binding), t.variadic);
		default:
			return t;
	}
}

fn Type*[] substitute_all(AnalyzerContext* context, Type*[] types, GenericBinding binding) @local
{
	Type*[] out = alloc::new_array(tmem, Type*, types.len);
	foreach (i, t : types) out[i] = substitute(context, t, binding);
	return out;
}

<*
 Generic parameter declarations whose parameters are in scope at `loc`: the enclosing declaration's,
 those of the type a method is declared on, and the module section's, with who declares each.
*>
struct ScopedGenerics @local
{
	GenericDecl* generics;
	Node* owner;
}

fn FixedList{ScopedGenerics, 3} generics_in_scope(AnalyzerContext* context, SourceFile* sf, Location loc) @local
{
	FixedList{ScopedGenerics, 3} out;
	if (!sf) return out;
	if (try decl = enclosing_top_level(sf, loc))
	{
		if (try own = generics_of(decl)) out.push({ own, decl });
		if (try receiver = receiver_type_expr(decl) && try name = cursor::raw_type_identifier(receiver))
		{
			if (try type = find_type_node_in_context(context, sf, name, loc) && try own = generics_of(type)) out.push({ own, type });
		}
	}
	sz section = section_at(sf, loc);
	if (section >= 0)
	{
		Node* md = sf.ast.statements[sf.ast.module_decls[section]];
		if (try own = generics_of(md)) out.push({ own, md });
	}
	return out;
}

<*
 The generic parameter `name` in scope at `loc`, or null.
*>
fn Type* generic_param_at(AnalyzerContext* context, SourceFile* sf, Location loc, String name) @local
{
	foreach (scoped : generics_in_scope(context, sf, loc))
	{
		if (!@ok(find_generic_param(scoped.generics, name))) continue;
		String owner = scoped.owner.kind == MODULE_DECL ? module_decl_name(scoped.owner) : qualified_name(context, scoped.owner);
		return context.lookup.generic_param(owner, name);
	}
	return null;
}

<*
 The type `decl` declares, named at `loc` of `sf`. A generic type named without arguments where its own
 parameters are in scope, as `Box` inside `module box <Type>`, is its instance on those parameters.
*>
fn Type* type_of_decl(AnalyzerContext* context, Node* decl, SourceFile* sf = null, Location loc = { -1, -1 })
{
	Ident*? name = cursor::decl_name(decl);
	if (catch name) return null;
	Type* t                = context.lookup.named(qualified_name(context, decl), name.text);
	GenericDecl*? generics = generic_params(context, decl);
	if (catch generics) return t;
	foreach (scoped : generics_in_scope(context, sf, loc))
	{
		if (scoped.generics == generics) return context.lookup.instance(t, generic_param_types(context, decl));
	}
	return t;
}

<*
 The type the type expression `node` names at `loc` of `sf`; null when unknown.
*>
fn Type* resolve(AnalyzerContext* context, SourceFile* sf, Node* node, Location loc = { -1, -1 })
{
	if (!node || node.kind != TYPE_EXPR) return null;
	TypeExpr* te = node.as(TypeExpr);
	if (loc.line < 0) loc = node.range.start;
	Type* t = resolve_shape(context, sf, te, loc);
	return t && te.optional ? context.lookup.optional_of(t) : t;
}

<*
 The type of `node`, resolved where it is written.
*>
fn Type* resolve_in_place(AnalyzerContext* context, Node* node)
{
	if (!node) return null;
	return resolve(context, source_file::file_of(context, node) ?? null, node, node.range.start);
}

fn Type* resolve_shape(AnalyzerContext* context, SourceFile* sf, TypeExpr* te, Location loc) @local
{
	Lookup* lookup = &context.lookup;
	switch (te.type_kind)
	{
		case TYPE_IDENTIFIER:
			Ident*? name = te.unresolved.name.get();
			if (catch name) return null;
			Node*? path    = te.unresolved.path.get();
			String written = name.text;
			if (try path)
			{
				written = string::tformat("%s%s", path.as(PathExpr).path.text, name.text);
			}
			else
			{
				if (try builtin = lookup.types.get(name.text)) return builtin;
				if (Type* param = generic_param_at(context, sf, loc, name.text)) return param;
				// A compile-time type parameter, `$Type`, belongs to the macro declaring it.
				if (name.text.starts_with("$") && sf)
				{
					if (try owner = enclosing_top_level(sf, loc)) return lookup.generic_param(qualified_name(context, owner), name.text);
				}
			}
			if (try decl = find_type_node_in_context(context, sf, written, loc)) return type_of_decl(context, decl, sf, loc);
			// An unknown type keeps its name for display.
			return lookup.named(written, name.text);
		case TYPE_POINTER:
			Type* inner = resolve(context, sf, te.modify.base, loc);
			return inner ? lookup.pointer_to(inner) : null;
		case TYPE_SLICE:
			Type* inner = resolve(context, sf, te.modify.base, loc);
			return inner ? lookup.slice_of(inner) : null;
		case TYPE_ARRAY:
			Type* inner = resolve(context, sf, te.array.base, loc);
			return inner ? lookup.array_of(inner, te.array.len_expr.spelling(tmem) ?: "*") : null;
		case TYPE_VECTOR:
			Type* inner = resolve(context, sf, te.array.base, loc);
			return inner ? lookup.vector_of(inner, te.array.len_expr.spelling(tmem) ?: "*") : null;
		case TYPE_GENERIC:
			Type* base = resolve(context, sf, te.generic.base, loc);
			if (!base) return null;
			Type*[] args = alloc::new_array(tmem, Type*, te.generic.params.len);
			foreach (i, arg : te.generic.params) args[i] = resolve_argument(context, sf, arg, loc);
			return lookup.instance(base.generic_base(), args);
		case TYPE_TYPEOF:
			return type_of(context, sf, te.expr, loc);
		case TYPE_TYPEFROM:
			if (try value = ct_value(context, sf, te.expr) && value.kind == TYPE) return value.type;
			return null;
		case TYPE_FUNCTION:
			Type* ret = resolve(context, sf, te.func.ret_type, loc) ?: lookup.builtin(VOID);
			List{Type*} params;
			params.tinit();
			bool variadic;
			foreach (p : te.func.params)
			{
				if (!p || p.kind != VAR_DECL) continue;
				Type* param = resolve(context, sf, p.as(VarDecl).type.get() ?? null, loc);
				if (!param) return null;
				params.push(param);
			}
			return lookup.function(ret, params.array_view(), variadic);
	}
}

<*
 A generic argument: a type, or a value as written.
*>
fn Type* resolve_argument(AnalyzerContext* context, SourceFile* sf, Node* arg, Location loc)
{
	if (!arg) return null;
	if (arg.kind == TYPE_EXPR) return resolve(context, sf, arg, loc);
	return context.lookup.constant(cursor::spelling(arg, tmem));
}

<*
 The declaration of the named type `t`, or of the generic type `t` is an instance of; null for any other
 type. Among platform variants, the one `sf` compiles at `loc` comes first.
 @return? NOT_FOUND
*>
fn Node*? decl_of(AnalyzerContext* context, Type* t, SourceFile* sf = null, Location loc = { -1, -1 })
{
	if (!t) return NOT_FOUND~;
	Type* base = t.generic_base();
	if (base.kind != TYPE_NAMED) return NOT_FOUND~;
	if (Type* outer = base.outer())
	{
		Node* holder = decl_of(context, outer, sf, loc)!;
		Node* child  = cursor::find_member_in_type(holder, base.name)!;
		return child.kind == STRUCT_DECL ? child : NOT_FOUND~;
	}
	foreach (entry : ranked(context, sf, loc, context.registry.types.get(base.qname) ?? (DeclInfo*)null))
	{
		if (entry.node) return entry.node;
	}
	return NOT_FOUND~;
}

<*
 The types the alias or typedef `t` stands for, with its generic arguments bound: two for an alias
 chosen by a ternary. None for any other type.
*>
fn FixedList{Type*, 2} alias_target_types(AnalyzerContext* context, Type* t)
{
	FixedList{Type*, 2} out;
	Node*? decl = decl_of(context, t);
	if (catch decl) return out;
	GenericBinding binding = binding_of(context, t);
	switch (decl.kind)
	{
		case TYPEDEF_DECL:
			if (Type* target = resolve_in_place(context, decl.as(TypedefDecl).base_type.get() ?? null)) out.push(substitute(context, target, binding));
		case ALIAS_DECL:
			Node*? target = decl.as(AliasDecl).target.get();
			if (catch target) break;
			if (target.kind == TERNARY_EXPR)
			{
				if (Type* then_type = resolve_in_place(context, target.as(TernaryExpr).then_expr)) out.push(substitute(context, then_type, binding));
				if (Type* else_type = resolve_in_place(context, target.as(TernaryExpr).else_expr)) out.push(substitute(context, else_type, binding));
			}
			else if (Type* aliased = alias_target(context, target))
			{
				out.push(substitute(context, aliased, binding));
			}
		default:
			break;
	}
	return out;
}

<*
 The type an alias's target `target` names: a type, or a compile-time value that is one, as a macro
 returning a `typeid`.
 @param [&in] target
*>
fn Type* alias_target(AnalyzerContext* context, Node* target) @local
{
	if (target.kind == TYPE_EXPR) return resolve_in_place(context, target);
	if (try value = ct_value(context, source_file::file_of(context, target) ?? null, target) && value.kind == TYPE) return value.type;
	return null;
}

<*
 What the typedef or alias `t` stands for, one step; with `inline_only`, typedefs that are not inline
 are not followed. Null when `t` is no such type.
*>
fn Type* aliased(AnalyzerContext* context, Type* t, bool inline_only = false)
{
	if (!t) return null;
	if (t.kind == TYPE_STRING) return context.lookup.slice_of(context.lookup.builtin(CHAR));
	if (t.kind != TYPE_NAMED) return null;
	Node*? decl = decl_of(context, t);
	if (catch decl) return null;
	if (decl.kind != TYPEDEF_DECL && decl.kind != ALIAS_DECL) return null;
	if (inline_only && decl.kind == TYPEDEF_DECL && !decl.as(TypedefDecl).is_inline) return null;
	FixedList{Type*, 2} targets = alias_target_types(context, t);
	return targets.len() ? targets[0] : null;
}

<*
 Whether `t` is declared by an alias.
*>
fn bool is_alias(AnalyzerContext* context, Type* t) => (decl_of(context, t).kind ?? NodeKind.ERROR) == ALIAS_DECL;

<*
 How many typedefs and aliases deep a type is followed, so that an
 invalid cycle cannot hang.
*>
const int MAX_ALIAS_DEPTH = 16;

<*
 `t` through its aliases: the type it is.
*>
fn Type* canonical(AnalyzerContext* context, Type* t)
{
	for (int depth = 0; depth < MAX_ALIAS_DEPTH && t && is_alias(context, t); depth++) t = aliased(context, t);
	return t;
}

<*
 Whether `a` and `b` are the same known type, aliases followed. An unknown type is the same as none.
*>
fn bool same_type(AnalyzerContext* context, Type* a, Type* b)
{
	Type* t = canonical(context, a);
	return t && t == canonical(context, b);
}

<*
 `t` through its aliases and typedefs: the type it is built on.
*>
fn Type* flatten(AnalyzerContext* context, Type* t)
{
	for (int depth = 0; depth < MAX_ALIAS_DEPTH && t; depth++)
	{
		Type* next = aliased(context, t);
		if (!next) return t;
		t = next;
	}
	return t;
}

<*
 `t` without its optional.
*>
fn Type* value_type(Type* t) => t && t.kind == TYPE_OPTIONAL ? t.inner : t;

<*
 `text`, code naming the parameters of `binding`, with each type identifier naming one replaced by the
 parameter's argument: `List{int}` for `List{Type}`. Literals and comments are left as they are.
*>
fn String bind_text(AnalyzerContext* context, String text, GenericBinding binding)
{
	if (!binding.params.len) return text;
	Lexer lexer;
	lexer.init(context, text);
	defer lexer.free();
	lexer::tokenize(&lexer);
	DString out;
	out.tinit();
	sz copied = 0;
	foreach (tok : lexer.tokens)
	{
		if (tok.kind != TYPE_IDENT && tok.kind != CT_TYPE_IDENT) continue;
		foreach (i, param : binding.params)
		{
			if (i >= binding.args.len || !binding.args[i] || param.name != tok.value()) continue;
			sz at = tok.text - text.ptr;
			out.append(text[copied:at - copied]);
			out.appendf("%s", binding.args[i]);
			copied = at + tok.value().len;
			break;
		}
	}
	out.append(text[copied..]);
	return out.str_view();
}

<*
 `t` as shown to the user, or empty when unknown.
*>
fn String type_name(Type* t) => t ? string::tformat("%s", t) : "";
