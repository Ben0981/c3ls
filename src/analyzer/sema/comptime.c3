module analyzer::sema::query;
import analyzer;

enum CtKind : char
{
	INTEGER,
	BOOLEAN,
	TYPE,
}

<*
 A value known at compile time.
*>
struct CtValue
{
	CtKind kind;
	union
	{
		int128 integer;
		bool boolean;
		Type* type;
	}
}

<*
 How deep constants and macro calls are evaluated into each other, so that a cycle cannot hang.
*>
const int MAX_CT_DEPTH = 32;

<*
 Evaluates compile-time expressions of `sf`: literals, constants, the `$` parameters `params` of the
 macro being evaluated with their `args`, target constants such as `$$C_INT_SIZE`, operators, and calls
 of macros through their `$switch`, `$if` and `return`. Anything else is unknown.
*>
struct CtEvaluator
{
	AnalyzerContext* context;
	SourceFile* sf;
	NodeArray params;
	CtValue[] args;
	int depth;
}

<*
 The value of `expr`, written in `sf`, when known at compile time.
 @return? CtEvaluator.value!
*>
fn CtValue? ct_value(AnalyzerContext* context, SourceFile* sf, Node* expr)
{
	CtEvaluator eval = { .context = context, .sf = sf };
	return eval.value(expr);
}

<*
 @return? NOT_FOUND
*>
fn CtValue? CtEvaluator.value(&self, Node* expr)
{
	if (!expr || expr.kind == ERROR || self.depth > MAX_CT_DEPTH) return NOT_FOUND~;
	switch (expr.kind)
	{
		case LITERAL_EXPR:
			LiteralExpr* lit = expr.as(LiteralExpr);
			switch (lit.literal_kind)
			{
				case INT_LITERAL:  return { .kind = INTEGER, .integer = (int128)lit.integer };
				case BOOL_LITERAL: return { .kind = BOOLEAN, .boolean = lit.boolean };
				default:           return NOT_FOUND~;
			}
		case GROUP_EXPR:
			return self.value(expr.as(GroupExpr).inner);
		case TYPE_EXPR:
			Type* type = resolve(self.context, self.sf, expr);
			if (!type) return NOT_FOUND~;
			return { .kind = TYPE, .type = type };
		case COMPILER_CONST_EXPR:
			return target_constant(self.context.target, expr.as(CompilerConstExpr).name.text);
		case IDENT_EXPR:
			return self.named(expr.as(IdentExpr));
		case ACCESS_EXPR:
			// `Type::typeid` is the type, as a compile-time `typeid`.
			AccessExpr* acc = expr.as(AccessExpr);
			if (acc.access_kind != STATIC || acc.member.spelling() != TypeProperty.TYPEID.name) return NOT_FOUND~;
			return self.value(acc.left);
		case UNARY_EXPR:
			UnaryExpr* ue   = expr.as(UnaryExpr);
			CtValue operand = self.value(ue.expr)!;
			switch (ue.operator)
			{
				case UNARYOP_NEG:    if (operand.kind == INTEGER) return { .kind = INTEGER, .integer = -operand.integer };
				case UNARYOP_BITNEG: if (operand.kind == INTEGER) return { .kind = INTEGER, .integer = ~operand.integer };
				case UNARYOP_NOT:    if (operand.kind == BOOLEAN) return { .kind = BOOLEAN, .boolean = !operand.boolean };
				case UNARYOP_PLUS:   if (operand.kind == INTEGER) return operand;
				default:             break;
			}
			return NOT_FOUND~;
		case BINARY_EXPR:
			return self.binary(expr.as(BinaryExpr));
		case TERNARY_EXPR:
			TernaryExpr* te = expr.as(TernaryExpr);
			CtValue cond    = self.value(te.cond)!;
			if (cond.kind != BOOLEAN) return NOT_FOUND~;
			return self.value(cond.boolean ? te.then_expr : te.else_expr);
		case CALL_EXPR:
			return self.call(expr.as(CallExpr));
		default:
			return NOT_FOUND~;
	}
}

<*
 The value of the constant or `$` parameter `ident` names.
 @param [&in] ident
 @return? NOT_FOUND
*>
fn CtValue? CtEvaluator.named(&self, IdentExpr* ident)
{
	String name = ident.ident.text;
	if (!@ok(ident.path_expr.get()))
	{
		foreach (idx, param : self.params)
		{
			if (param.as(VarDecl).name.is(name)) return self.args[idx];
		}
	}
	Location loc = ident.range.start;
	Node* decl;
	if (try path = ident.path_expr.get())
	{
		Module* mod = resolve_module_for_prefix(self.context, self.sf, loc, path.as(PathExpr).path.text.strip_suffix("::"), name)!;
		decl = find_symbol_in_module(self.context, mod, name, self.sf, loc)!;
	}
	else
	{
		decl = find_symbol_in_context(self.context, self.sf, name, loc)!;
	}
	if (decl.kind != VAR_DECL || !decl.as(VarDecl).var_flags.is_const) return NOT_FOUND~;
	Node* init        = (decl.as(VarDecl).init_expr.get() ?? NOT_FOUND~)!;
	CtEvaluator inner = { .context = self.context, .sf = source_file::file_of(self.context, decl)!, .depth = self.depth + 1 };
	return inner.value(init);
}

<*
 @return? NOT_FOUND
*>
fn CtValue? CtEvaluator.binary(&self, BinaryExpr* be)
{
	CtValue left = self.value(be.left)!;
	// `&&` and `||` are decided by their left side when it can.
	if (left.kind == BOOLEAN && (be.op == OP_AND || be.op == OP_CT_AND) && !left.boolean) return left;
	if (left.kind == BOOLEAN && (be.op == OP_OR || be.op == OP_CT_OR) && left.boolean) return left;
	CtValue right = self.value(be.right)!;
	if (left.kind != right.kind) return NOT_FOUND~;
	switch (left.kind)
	{
		case BOOLEAN:
			switch (be.op)
			{
				case OP_AND:
				case OP_CT_AND:
				case OP_OR:
				case OP_CT_OR: return right;
				case OP_EQ:    return { .kind = BOOLEAN, .boolean = left.boolean == right.boolean };
				case OP_NE:    return { .kind = BOOLEAN, .boolean = left.boolean != right.boolean };
				default:       return NOT_FOUND~;
			}
		case TYPE:
			switch (be.op)
			{
				case OP_EQ: return { .kind = BOOLEAN, .boolean = same_type(self.context, left.type, right.type) };
				case OP_NE: return { .kind = BOOLEAN, .boolean = !same_type(self.context, left.type, right.type) };
				default:    return NOT_FOUND~;
			}
		case INTEGER:
			int128 left_int = left.integer;
			int128 right_int = right.integer;
			switch (be.op)
			{
				case OP_ADD:     return { .kind = INTEGER, .integer = left_int + right_int };
				case OP_SUB:     return { .kind = INTEGER, .integer = left_int - right_int };
				case OP_MULT:    return { .kind = INTEGER, .integer = left_int * right_int };
				case OP_DIV:     if (right_int != 0) return { .kind = INTEGER, .integer = left_int / right_int };
				case OP_MOD:     if (right_int != 0) return { .kind = INTEGER, .integer = left_int % right_int };
				case OP_SHL:     if (right_int >= 0 && right_int < 128) return { .kind = INTEGER, .integer = left_int << right_int };
				case OP_SHR:     if (right_int >= 0 && right_int < 128) return { .kind = INTEGER, .integer = left_int >> right_int };
				case OP_BIT_AND: return { .kind = INTEGER, .integer = left_int & right_int };
				case OP_BIT_OR:  return { .kind = INTEGER, .integer = left_int | right_int };
				case OP_BIT_XOR: return { .kind = INTEGER, .integer = left_int ^ right_int };
				case OP_EQ:      return { .kind = BOOLEAN, .boolean = left_int == right_int };
				case OP_NE:      return { .kind = BOOLEAN, .boolean = left_int != right_int };
				case OP_LT:      return { .kind = BOOLEAN, .boolean = left_int < right_int };
				case OP_LE:      return { .kind = BOOLEAN, .boolean = left_int <= right_int };
				case OP_GT:      return { .kind = BOOLEAN, .boolean = left_int > right_int };
				case OP_GE:      return { .kind = BOOLEAN, .boolean = left_int >= right_int };
				default:         break;
			}
			return NOT_FOUND~;
	}
}

<*
 What the macro `call` invokes returns, its `$` parameters bound to the call's arguments.
 @return? NOT_FOUND
*>
fn CtValue? CtEvaluator.call(&self, CallExpr* call)
{
	CallTarget target = call_target(self.context, self.sf, call);
	if (!target.decl || target.decl.kind != MACRO_DECL) return NOT_FOUND~;
	MacroDecl* mac = target.decl.as(MacroDecl);
	if (call.args.len != mac.params.len) return NOT_FOUND~;
	// `CtValue` holds an `int128`, aligned beyond a plain allocation.
	CtValue[] args = alloc::new_array_aligned(tmem, CtValue, mac.params.len);
	foreach (idx, param : mac.params)
	{
		// Only compile-time parameters are known in the body.
		if (!param || param.kind != VAR_DECL || !param.as(VarDecl).name.text().starts_with("$")) return NOT_FOUND~;
		args[idx] = self.value(call.args[idx])!;
	}
	CtEvaluator body = {
		.context = self.context, .sf = source_file::file_of(self.context, target.decl)!, .params = mac.params, .args = args, .depth = self.depth + 1
	};
	// A macro returning nothing has no value.
	return body.returned((mac.body.get() ?? NOT_FOUND~)!) ?? NOT_FOUND~;
}

<* A compile-time statement that returns nothing, which leaves the search to the next one. *>
faultdef NO_RETURN;

<*
 The value the compile-time statement `stmt` returns: NO_RETURN when it returns nothing; unknown
 when it cannot be followed at compile time.
 @return? NO_RETURN, NOT_FOUND
*>
fn CtValue? CtEvaluator.returned(&self, Node* stmt)
{
	if (!stmt || stmt.kind == ERROR) return NOT_FOUND~;
	switch (stmt.kind)
	{
		case RETURN_STMT:
			return self.value((stmt.as(ReturnStmt).expr.get() ?? NOT_FOUND~)!);
		case COMPOUND_STMT:
			return self.returned_from(stmt.as(CompoundStmt).statements);
		case CT_IF_STMT:
			CtIfStmt* ct_if = stmt.as(CtIfStmt);
			CtValue cond    = self.value(ct_if.expr)!;
			if (cond.kind != BOOLEAN) return NOT_FOUND~;
			return self.returned_from(cond.boolean ? ct_if.then_stmts : ct_if.else_stmts);
		case CT_SWITCH_STMT:
			return self.switched(stmt.as(CtSwitchStmt));
		default:
			return NOT_FOUND~;
	}
}

<*
 @return? NO_RETURN, NOT_FOUND
*>
fn CtValue? CtEvaluator.returned_from(&self, NodeArray stmts)
{
	foreach (stmt : stmts)
	{
		CtValue? value = self.returned(stmt);
		if (catch failure = value)
		{
			if (failure == NO_RETURN) continue;
			return failure~;
		}
		return value;
	}
	return NO_RETURN~;
}

<*
 What the `$switch` returns: the body of its first case equal to its value, or of the first true case
 when it has no value; an empty case takes the next body, and `$default` any value.
 @return? NO_RETURN, NOT_FOUND
*>
fn CtValue? CtEvaluator.switched(&self, CtSwitchStmt* sw)
{
	Node*? cond = sw.cond.get();
	CtValue subject;
	if (try cond) subject = self.value(cond)!;
	bool matched;
	foreach (case_node : sw.cases)
	{
		if (!case_node) return NOT_FOUND~;
		Node* body;
		switch (case_node.kind)
		{
			case CASE_STMT:
				CaseStmt* cs = case_node.as(CaseStmt);
				if (!matched)
				{
					if (@ok(cs.to_expr.get())) return NOT_FOUND~;
					CtValue value = self.value(cs.expr)!;
					if (@ok(cond))
					{
						matched = self.binary_values(subject, value)!.boolean;
					}
					else
					{
						if (value.kind != BOOLEAN) return NOT_FOUND~;
						matched = value.boolean;
					}
				}
				body = cs.body;
			case DEFAULT_STMT:
				matched = true;
				body = case_node.as(DefaultStmt).body;
			default:
				return NOT_FOUND~;
		}
		if (!matched) continue;
		if (body.kind == COMPOUND_STMT && !body.as(CompoundStmt).statements.len) continue;
		return self.returned(body);
	}
	return NO_RETURN~;
}

<*
 Whether `left` equals `right`, as a `$case` compares them.
 @return? NOT_FOUND
*>
fn CtValue? CtEvaluator.binary_values(&self, CtValue left, CtValue right)
{
	if (left.kind != right.kind) return NOT_FOUND~;
	switch (left.kind)
	{
		case INTEGER: return { .kind = BOOLEAN, .boolean = left.integer == right.integer };
		case BOOLEAN: return { .kind = BOOLEAN, .boolean = left.boolean == right.boolean };
		case TYPE:    return { .kind = BOOLEAN, .boolean = same_type(self.context, left.type, right.type) };
	}
}

<*
 The value of the target constant `$$name` for `target`, when known.
 @return? NOT_FOUND
*>
fn CtValue? target_constant(Target target, String name) @local
{
	switch (name)
	{
		case "C_SHORT_SIZE":     return { .kind = INTEGER, .integer = c_type_bits(target, SHORT)! };
		case "C_INT_SIZE":       return { .kind = INTEGER, .integer = c_type_bits(target, INT)! };
		case "C_LONG_SIZE":      return { .kind = INTEGER, .integer = c_type_bits(target, LONG)! };
		case "C_LONG_LONG_SIZE": return { .kind = INTEGER, .integer = c_type_bits(target, LONG_LONG)! };
		case "POINTER_SIZE":
			int bits = arch::ptr_size(target.os, target.arch) * 8;
			if (!bits) return NOT_FOUND~;
			return { .kind = INTEGER, .integer = bits };
		default: return NOT_FOUND~;
	}
}

enum CType : char
{
	SHORT,
	INT,
	LONG,
	LONG_LONG,
}

<*
 Bits of the C type `type` on `target`; unknown for a `long` on an unsupported architecture.
 @return? NOT_FOUND
*>
fn int? c_type_bits(Target target, CType type) @local
{
	if (target.os == OsType.UNKNOWN && (target.arch == ArchType.MSP430 || target.arch == ArchType.AVR))
	{
		switch (type)
		{
			case SHORT:
			case INT:       return 16;
			case LONG:      return 32;
			case LONG_LONG: return 64;
		}
	}
	switch (type)
	{
		case SHORT: return 16;
		case INT:   return 32;
		case LONG:
			if (target.os == OsType.WIN32) return 32;
			int bits = arch::ptr_size(target.os, target.arch) * 8;
			return bits ?: NOT_FOUND~;
		case LONG_LONG: return 64;
	}
}