module analyzer::parser;

import std::io;
import std::collections::list;
import analyzer::core;
import analyzer::lexer;

fn bool is_keyword_ident(TokenKind type)
{
	return type.is_keyword();
}

fn bool is_base_type(TokenKind kind)
{
	return kind.is_base_type();
}

fn bool is_non_type_ident(TokenKind kind)
{
	return kind == IDENT || kind == HASH_IDENT || kind == CT_IDENT;
}

fn bool is_type(ParseContext* ctx)
{
	TokenKind kind = ctx.current.kind;

	if (is_type_primitive(kind)) return true;
	if (kind == TYPE_IDENT) return true;

	if (kind == IDENT && ctx.peek(1).kind == SCOPE)
	{
		int offset = 2;
		while (ctx.peek(offset).kind == IDENT && ctx.peek(offset + 1).kind == SCOPE)
		{
			offset += 2;
		}
		if (ctx.peek(offset).kind == TYPE_IDENT) return true;
	}

	return false;
}

<*
 Index of the token after the group opened by `open` at `ctx.peek(i)`.
 @param [&in] ctx
*>
fn int skip_group(ParseContext* ctx, int offset, TokenKind open, TokenKind close) @local
{
	int depth = 0;
	for (; !ctx.peek(offset).is_eof(); offset++)
	{
		TokenKind kind = ctx.peek(offset).kind;
		if (kind == open) depth++;
		if (kind == close && --depth == 0) return offset + 1;
	}
	return offset;
}

<*
 Whether an attribute starts at the current token: `@name`, `@Type`, `mod::@Type`, or a lone `@` whose name is
 not typed yet.
 @param [&in] ctx
*>
fn bool starts_attribute(ParseContext* ctx)
{
	if (ctx.is(AT_IDENT) || ctx.is(AT_TYPE_IDENT) || ctx.is(AT)) return true;
	int offset;
	while (ctx.peek(offset).kind == IDENT && ctx.peek(offset + 1).kind == SCOPE) offset += 2;
	return offset > 0 && ctx.peek(offset).kind == AT_TYPE_IDENT;
}

<*
 Whether the tokens at the cursor are a type followed by a name, which
 starts a declaration and never continues an expression.
 @param [&in] ctx
*>
fn bool starts_declaration(ParseContext* ctx)
{
	int end = type_end(ctx, 0);
	if (end < 0) return false;
	TokenKind next = ctx.peek(end).kind;
	return next == IDENT || next == CT_IDENT;
}

<*
 Index of the token after the type starting at `ctx.peek(at)`, or -1 when no type starts there.
 @param [&in] ctx
*>
fn int type_end(ParseContext* ctx, int at) @local
{
	TokenKind kind = ctx.peek(at).kind;
	int offset = at;
	switch
	{
		case is_type_primitive(kind):
		case kind == TYPE_IDENT:
			offset++;
		case kind == IDENT && ctx.peek(at + 1).kind == SCOPE:
			while (ctx.peek(offset).kind == IDENT && ctx.peek(offset + 1).kind == SCOPE) offset += 2;
			if (ctx.peek(offset).kind != TYPE_IDENT) return -1;
			offset++;
		default:
			return -1;
	}
	while (true)
	{
		switch (ctx.peek(offset).kind)
		{
			case QUESTION:
			case ASTERISK:
				offset++;
			case LBRACKET:
				offset = skip_group(ctx, offset, LBRACKET, RBRACKET);
			case LVEC:
				offset = skip_group(ctx, offset, LVEC, RVEC);
				if (ctx.peek(offset).kind == AT_IDENT) offset++;
			case LBRACE:
				offset = skip_group(ctx, offset, LBRACE, RBRACE);
			default:
				return offset;
		}
	}
}

<*
 Whether the `fn` at the current token starts a function or method declaration, never a function type:
 a function type has no name.
 @param [&in] ctx
*>
fn bool starts_fn_declaration(ParseContext* ctx)
{
	if (!ctx.is(FN)) return false;
	int end = type_end(ctx, 1);
	if (end < 0) return false;
	switch (ctx.peek(end).kind)
	{
		case IDENT:
		case AT_IDENT:
			return true;
		default:
			int receiver_end = type_end(ctx, end);
			return receiver_end >= 0 && ctx.peek(receiver_end).kind == DOT;
	}
}

<*
 Append an arena-owned node slice into a temporary node list.
 @param [&inout] list : "Destination list."
 @param nodes : "Nodes to append."
*>
fn void append_node_array(List{Node*} * list, NodeArray nodes)
{
	foreach (node : nodes)
	{
		list.push(node);
	}
}

<*
 Parse attributes at the current token and append them into an existing list.
 @require(scope.ctx != null) : "Parser context to consume attributes from."
 @param [&inout] parent_node : "Node receiving visibility and has-attributes side effects."
 @param [&inout] list : "Destination list for parsed ATTRIBUTE_DECL nodes."
*>
fn void parse_attributes_into(ContextScope scope, Node* parent_node, List{Node*} * list, AttributeParseFlags flags = {})
{
	ParseContext* ctx = scope.ctx;
	if (starts_attribute(ctx))
	{
		append_node_array(list, parse_attributes(scope, parent_node, flags));
	}
}

fn bool is_type_primitive(TokenKind kind)
{
	return kind.is_base_type() || kind == CT_TYPE_IDENT || kind == CT_TYPEOF || kind == CT_TYPEFROM;
}

fn bool can_start_expression(TokenKind kind)
{
	diagnostics::log_debug("can_start_expr: %s", kind.description);

	if (is_keyword_ident(kind) || is_base_type(kind) || is_type_primitive(kind))
	{
		return true;
	}

	switch (kind)
	{
		case IDENT:
		case AT_IDENT:
		case TYPE_IDENT:
		case CT_TYPE_IDENT:
		case CT_IDENT:
		case CONST_IDENT:
		case HASH_IDENT:
		case HASH_TYPE_IDENT:
		case HASH_CONST_IDENT:
		case BUILTIN:
		case CT_EVAL:
		case CT_EMBED:
		case CT_DEFINED:
		case CT_FEATURE:
		case CT_STRINGIFY:
		case CT_VAARG:
		case CT_REFLECT:
		case LENGTHOF:
		case FN:
		case ELLIPSIS:
		case FLOAT_DECIMAL_LITERAL:
		case FLOAT_HEX_LITERAL:
		case INT_DECIMAL_LITERAL:
		case INT_HEX_LITERAL:
		case INT_OCTAL_LITERAL:
		case INT_BIN_LITERAL:
		case STRING_LITERAL:
		case CHAR_LITERAL:
		case BYTES_LITERAL:
		case TRUE:
		case FALSE:
		case NULL:
		case LPAREN:
		case PLUS:
		case PLUSPLUS:
		case MINUS:
		case MINUSMINUS:
		case BANG:
		case BANGBANG:
		case BIT_NOT:
		case AMP:
		case AND:
		case ASTERISK:
		case LBRACE:
			return true;
		default:
			return false;
	}
}

fn bool token_type_ends_case(TokenKind kind)
{
	return kind == CASE || kind == DEFAULT || kind == CT_DEFAULT || kind == RBRACE || kind == CT_CASE
	|| kind == CT_ENDSWITCH;
}

fn bool check_if_typed_parameter(ParseContext* ctx)
{
	TokenKind first = ctx.current.kind;

	if (first == CT_TYPE_IDENT)
	{
		TokenKind next = ctx.peek(1).kind;
		if (next == COMMA || next == RPAREN || next == EQ || next == EOS)
		{
			return false;
		}
		return true;
	}

	return is_type(ctx) || first == FN;
}

fn Node* alloc_any_type_expr(ParseContext* ctx)
{
	TypeExpr* type_node = ctx.ast.alloc_node(TypeExpr, ctx.current.range());

	type_node.type_kind = TYPE_IDENTIFIER;
	type_node.flags.is_synthetic = true;
	Ident* any_name = ctx.ident_string("any");
	any_name.range = ctx.current.range();
	type_node.unresolved.name.set(any_name);

	return type_node;
}
