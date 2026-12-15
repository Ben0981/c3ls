module lsp::name_resolution_test @test;
import lsp;

<* Declarations of every kind in `t` and in the other module `t::other`, which `t` imports. *>
const String HEAD = "module t::other;\nfn void helper() {}\nmacro @twice(x) => x * 2;\nint other_global = 1;\nconst int OTHER_LIMIT = 3;\nfaultdef OTHER_FAULT;\nstruct Shape { int w; }\nfn void exported() @builtin {}\nmodule t;\nimport t::other;\nstruct Point { int x; }\nfn int Point.count(&self) => self.x;\nenum Color\n{\n\tRED,\n\tGREEN\n}\nfn void local_fn() {}\nmacro local_mac(x) => x;\nint local_global = 2;\nconst int LOCAL_LIMIT = 4;\nfaultdef LOCAL_FAULT;\nfn void take(Color c) {}\nfn Color give() { return RED; }\n";

struct ResolveCase
{
	String body;
	String lines;
}

macro void check(ResolveCase[] cases)
{
	DString wrong;
	wrong.tinit();
	foreach (c : cases)
	{
		String got = local_scope_test::definition_lines(string::tformat("%sfn void run(int prm)\n{\n\t%s\n}\n", HEAD, c.body));
		if (got != c.lines) wrong.appendf("\n`%s` goes to line `%s`, not `%s`", c.body, got, c.lines);
	}
	assert(!wrong.len(), "%s", wrong);
}

fn void names_resolve_where_c3c_resolves_them()
{
	ResolveCase[*] cases = {
		{ "int a = |prm;", "24 " },
		{ "int a = 1; int b = |a;", "26 " },
		{ "|local_fn();", "17 " },
		{ "int v = |local_mac(1);", "18 " },
		{ "int g = |local_global;", "19 " },
		{ "int l = |LOCAL_LIMIT;", "20 " },
		{ "fault f = |LOCAL_FAULT;", "21 " },
		{ "|Shape s;", "6 " },
		{ "|exported();", "7 " },
		{ "other::|helper();", "1 " },
		{ "int q = other::|OTHER_LIMIT;", "4 " },
		{ "Color c = |RED;", "14 " },
		{ "Color c; c = |GREEN;", "15 " },
		{ "Color c; bool b = c == |GREEN;", "15 " },
		{ "Color? oc = RED; Color c = oc ?? |GREEN;", "15 " },
		{ "Color c; switch (c) { case |GREEN: break; default: break; }", "15 " },
		{ "take(|RED);", "14 " },
		{ "Color[2] cs = { |RED, GREEN };", "14 " },
		{ "Color c = (fn Color() { return |GREEN; })();", "15 " },
	};
	check(&cases);
	// A bare enum value takes the enum a `return` expects.
	test::eq(local_scope_test::definition_lines(HEAD.treplace("return RED;", "return |RED;")), "14 ");
}

fn void names_c3c_rejects_resolve_nowhere()
{
	// c3c: a bare name is never a method or a field, an enum value needs an enum where it is used,
	// other modules' functions, macros, globals and faults need their module, a variable is not its own value.
	ResolveCase[*] cases = {
		{ "int y = |count;", "" },
		{ "int y = |x;", "" },
		{ "int r = (int)|GREEN;", "" },
		{ "Color c; bool b = |GREEN == c;", "" },
		{ "|helper();", "" },
		{ "int g = |other_global;", "" },
		{ "int l = |OTHER_LIMIT;", "" },
		{ "fault f = |OTHER_FAULT;", "" },
		{ "int v = |@twice(1);", "" },
		{ "int count = |count + 1;", "" },
		{ "int z = t::|count;", "" },
	};
	check(&cases);
}

fn void explicit_import_comes_before_the_implicit_stdlib()
{
	// c3c: `TypeKind` is the imported `lib::TypeKind`, not the implicitly imported `std::core::types::TypeKind`.
	String src = "module std::core::types;\nenum TypeKind { VOID, BOOL }\nmodule lib;\nenum TypeKind\n{\n\tTYPE_VOID,\n\tTYPE_BOOL\n}\nmodule app;\nimport lib;\nenum Primitive : int (TypeKind kind)\n{\n\tNOTHING { %s },\n\tTRUTH { TYPE_BOOL }\n}\nfn void run()\n{\n\tTypeKind k = %s;\n}\n";
	test::eq(local_scope_test::definition_lines(string::tformat(src, "|TYPE_VOID", "TYPE_BOOL")), "5 ");
	test::eq(local_scope_test::definition_lines(string::tformat(src, "TYPE_VOID", "|TYPE_BOOL")), "6 ");
}

fn void implicit_stdlib_type_comes_before_an_imported_generic_one()
{
	// c3c: with `import lib::gen`, `TypeKind` is still `std::core::types::TypeKind`, not the generic `lib::gen::TypeKind`.
	String src = "module std::core::types;\nenum TypeKind\n{\n\tVOID,\n\tBOOL\n}\nmodule lib::gen <Type>;\nstruct TypeKind { Type v; }\nmodule app;\nimport lib::gen;\nfn void run()\n{\n\t%s k = %s;\n}\n";
	test::eq(local_scope_test::definition_lines(string::tformat(src, "|TypeKind", "VOID")), "1 ");
	test::eq(local_scope_test::definition_lines(string::tformat(src, "TypeKind", "|VOID")), "3 ");
}

fn void imported_submodule_type_comes_before_the_implicit_stdlib()
{
	// c3c: with `import lib`, `TypeKind` is `lib::core::TypeKind`, not `std::core::types::TypeKind`.
	String src = "module std::core::types;\nenum TypeKind { VOID, BOOL }\nmodule lib::core;\nenum TypeKind\n{\n\tTYPE_I8,\n\tTYPE_BOOL\n}\nstruct Type { TypeKind kind; }\nmodule app;\nimport lib;\nfn bool is_small(Type* t) => t.kind == %s;\n";
	test::eq(local_scope_test::definition_lines(string::tformat(src, "|TYPE_I8")), "5 ");
}

fn void unwrapping_try_names_the_variable_and_compile_time_branches_the_first()
{
	// c3c: `try x` unwraps the variable `x`; only `try x = value` declares one.
	String src = "module t;\nfn int? maybe() => 1;\nfn void main()\n{\n\tint? x = maybe();\n\tif (try %s) { int y = %s; (void)y; }\n\t$if $defined(int):\n\t\tint val = 1;\n\t$else\n\t\tint val = 2;\n\t$endif\n\tint z = %s;\n}\n";
	test::eq(local_scope_test::definition_lines(string::tformat(src, "|x", "x", "val")), "4 ");
	test::eq(local_scope_test::definition_lines(string::tformat(src, "x", "|x", "val")), "4 ");
	test::eq(local_scope_test::definition_lines(string::tformat(src, "x", "x", "|val")), "7 ");
}

fn void enum_values_resolve_in_initializers()
{
	// c3c infers the enum from the field, element or struct position the value initializes.
	String head = "module t;\nenum Kind\n{\n\tVAR_DECL,\n\tFN_DECL\n}\nstruct Item { Kind kind; int x; }\nstruct Outer { Item inner; }\nfn void main(String[] args)\n{\n\tbool b = args.len > 1;\n\t";
	ResolveCase[*] cases = {
		{ "Item a = { .kind = |FN_DECL, .x = 1 };", "4 " },
		{ "Item c = { .kind = b ? |FN_DECL : VAR_DECL };", "4 " },
		{ "Item d = { |FN_DECL, 2 };", "4 " },
		{ "Outer o = { .inner = { .kind = |VAR_DECL } };", "3 " },
		{ "Kind[] ks = (Kind[]){ |FN_DECL, VAR_DECL };", "4 " },
	};
	DString wrong;
	wrong.tinit();
	foreach (c : cases)
	{
		String got = local_scope_test::definition_lines(string::tformat("%s%s\n}\n", head, c.body));
		if (got != c.lines) wrong.appendf("\n`%s` goes to line `%s`, not `%s`", c.body, got, c.lines);
	}
	assert(!wrong.len(), "%s", wrong);
}

fn void plain_type_comes_before_a_generic_modules_type()
{
	// c3c: a bare `Node` is the non-generic `lib::plain::Node`, not `lib::gen::Node`.
	String src = "module lib::gen <Type>;\nstruct Node { Type v; }\nmodule lib::plain;\nenum Kind { VAR_DECL, FN_DECL }\nstruct Node { Kind kind; }\nmodule app;\nimport lib;\nfn bool is_fn(%s* n) => n.kind == %s;\n";
	test::eq(local_scope_test::definition_lines(string::tformat(src, "|Node", "FN_DECL")), "4 ");
	test::eq(local_scope_test::definition_lines(string::tformat(src, "Node", "|FN_DECL")), "3 ");
	String named = "module lib::gen <Type>;\nstruct Node { Type v; }\nmodule lib::plain;\nenum Kind { VAR_DECL, FN_DECL }\nstruct Node { Kind kind; }\nmodule app;\nimport lib::gen, lib::plain;\nfn bool is_fn(%s* n) => n.kind == FN_DECL;\n";
	test::eq(local_scope_test::definition_lines(string::tformat(named, "|Node")), "4 ");
}

fn void trailing_body_parameters_have_the_type_the_macro_passes()
{
	// c3c types `v` as what the macro passes to `@body`, with the receiver's generic arguments bound.
	String head = "module t::box <Type>;\nstruct Box { Type value; }\nmacro Box.@with(&self; @body(value)) { @body(self.value); }\nmacro Box.@with_typed(&self; @body(Type value)) { @body(self.value); }\nmacro Box.@entry(&self; @body(Type* entry)) { @body(&self.value); }\nmacro Box.@nested(&self; @body(value)) { self.@entry(; Type* e) { @body(*e); }; }\nmodule t;\nimport t::box;\nstruct Point { int x; }\nfn void main()\n{\n\tBox{Point} b;\n\t";
	ResolveCase[*] cases = {
		{ "b.@with(; v) { int a = v.|x; };", "8 " },
		{ "b.@with_typed(; w) { int c = w.|x; };", "8 " },
		{ "b.@entry(; p) { int d = p.|x; };", "8 " },
		{ "b.@nested(; n) { int e = n.|x; };", "8 " },
	};
	DString wrong;
	wrong.tinit();
	foreach (c : cases)
	{
		String got = local_scope_test::definition_lines(string::tformat("%s%s\n}\n", head, c.body));
		if (got != c.lines) wrong.appendf("\n`%s` goes to line `%s`, not `%s`", c.body, got, c.lines);
	}
	assert(!wrong.len(), "%s", wrong);
}

fn void enum_values_resolve_through_type_properties_and_macro_results()
{
	// c3c: `Prim::values` is a `Prim[]`, `from_ordinal` a `Prim`, `lookup_field` a `Prim?`; a macro
	// without a return type returns the type of its returns, with its compile-time type arguments bound.
	String head = "module t;\nenum Kind { AA, BB }\nenum Prim : int (Kind kind) { X { AA }, Y { BB } }\nstruct Node { Kind kind; }\nmacro Node.as(&self, $Type) => ($Type*)self;\nmacro pick(Node* a, Node* b, bool first) { if (first) return a; return b; }\nfn void main()\n{\n\tNode nd;\n\t";
	ResolveCase[*] cases = {
		{ "foreach (pt : Prim::values) { bool c = pt.kind == |BB; (void)c; }", "1 " },
		{ "bool e = Prim::from_ordinal(0).kind == |BB;", "1 " },
		{ "if (try found = Prim::lookup_field(kind, Kind.AA)) { bool f = found.kind == |BB; (void)f; }", "1 " },
		{ "bool d = nd.as(Node).kind == |BB;", "1 " },
		{ "bool g = pick(&nd, &nd, true).kind == |BB;", "1 " },
	};
	DString wrong;
	wrong.tinit();
	foreach (c : cases)
	{
		String got = local_scope_test::definition_lines(string::tformat("%s%s\n}\n", head, c.body));
		if (got != c.lines) wrong.appendf("\n`%s` goes to line `%s`, not `%s`", c.body, got, c.lines);
	}
	assert(!wrong.len(), "%s", wrong);
}

fn void enum_values_resolve_in_compile_time_cases()
{
	// c3c infers the enum of a `$case` value from the `$switch` value.
	String src = "module t;\nenum Env { NORMAL, SMALL }\nconst Env ENV = NORMAL;\nmacro sz size() @const\n{\n\t$switch ENV:\n\t\t$case |SMALL: return 1;\n\t$endswitch\n}\n";
	test::eq(local_scope_test::definition_lines(src), "1 ");
}

fn void lookup_field_names_an_associated_value()
{
	// c3c reads the first argument of `lookup_field` as an associated value of the enum, even beside a local of that name.
	String src = "module t;\nenum Kind { AA, BB }\nalias Alias = Prim;\nenum Prim : int (Kind kind, String name) { X { AA, \"x\" }, Y { BB, \"y\" } }\nfn void main()\n{\n\tString name = \"kind\";\n\tPrim? p = %s::lookup_field(%s, \"y\");\n\tsz q = %s;\n}\n";
	test::eq(local_scope_test::definition_lines(string::tformat(src, "Prim", "|name", "0")), "3 ");
	test::eq(local_scope_test::definition_lines(string::tformat(src, "Alias", "|kind", "0")), "3 ");
	test::eq(local_scope_test::definition_lines(string::tformat(src, "Prim", "|nope", "0")), "");
	test::eq(local_scope_test::definition_lines(string::tformat(src, "Prim", "name", "|name.len")), "6 ");
}

