module lsp::generic_extension_test;
import lsp, uri;

const String PATH = "/virtual/group.c3";

<*
 Position of the `occurrence`th `marker` in `source`, from 0, moved `shift` columns on.
*>
fn LspPosition position_of(String source, String marker, int occurrence = 0, int shift = 0)
{
	sz offset = -1;
	for (int seen = 0; seen <= occurrence; seen++) offset = source[offset + 1..].index_of(marker)!! + offset + 1;
	String before = source[:offset];
	sz line_start = (before.rindex_of_char('\n') ?? -1) + 1;
	return { before.count("\n"), offset - line_start + shift };
}

fn LspProject* open(String source)
{
	LspProject* proj = mem::new(LspProject);
	proj.init(mem);
	proj.workspace.process_file(PATH, source);
	return proj;
}

fn void close(LspProject* proj)
{
	proj.free();
	mem::free(proj);
}

<*
 Line of the declaration go-to-definition finds from `pos`, or -1.
*>
fn int definition_line(LspProject* proj, LspPosition pos)
{
	LspLocation[] found = definition::goto_definition(proj, uri::from_file_path(tmem, PATH), pos) ?? {};
	return found.len ? (int)found[0].range.start.line : -1;
}

fn String labels(LspProject* proj, LspPosition pos)
{
	DString out;
	out.tinit();
	foreach (item : completion::resolve(proj, uri::from_file_path(tmem, PATH), pos, { .triggerKind = INVOKED }) ?? {}) out.appendf("%s ", item.label);
	return out.str_view().trim();
}

struct RootCase
{
	String source;
	<* Line of the declaration `<.name>` joins, as c3c finds it; -1 where c3c reports none. *>
	int root_line;
}

fn void the_root_is_found_as_c3c_finds_it() @test
{
	RootCase[*] cases = {
		{ "module foo;\nstruct Foo <Type> { Type a; }\nstruct Baz <.Foo> { Foo f; Type b; }\n", 1 },
		{ "module foo <Type>;\nconst Type FOO = 1;\nstruct Foo { Type x; }\nmodule foo;\nstruct Baz <.FOO> { Type[] t; Foo f; }\n", 1 },
		{ "module foo;\nfn Type get(Type t) <Type> => t;\nconst SIZE <.get> = Type::size;\n", 1 },
		{ "module foo;\nstruct Foo <Type> @if(false) { Type a; }\nstruct Baz <.Foo> { Type b; }\n", 1 },
		{ "module foo;\nstruct Foo <Type> @local { Type a; }\nstruct Baz <.Foo> @local { Type b; }\n", 1 },
		// c3c: "'Foo' is not a generic declaration in this module."
		{ "module foo <Type> @local;\nstruct Foo { Type a; }\nmodule foo <.Foo>;\nstruct Baz { Type c; }\n", -1 },
		{ "module foo;\n$featdef USE_FOO;\nstruct Foo <Type> @feat(USE_FOO) { Type a; }\nstruct Baz <.Foo> { Type b; }\n", -1 },
		{ "module foo;\nstruct Foo { int a; }\nstruct Baz <.Foo> { int b; }\n", -1 },
		{ "module foo;\nstruct Foo <Type> { Type a; }\nfn void Foo.m(&self) {}\nconst Q <.m> = 1;\n", -1 },
		{ "module bar;\nstruct Foo <Type> { Type a; }\nmodule foo;\nstruct Baz <.Foo> { Type b; }\n", -1 },
		// c3c: "'Baz' is a generic extension itself, refer to the generic declaration it is grouped with instead."
		{ "module foo;\nstruct Foo <Type> { Type a; }\nstruct Baz <.Foo> { Type b; }\nstruct Qux <.Baz> { Type c; }\n", -1 },
	};
	foreach (entry : cases)
	{
		LspProject* proj = open(entry.source);
		defer close(proj);
		// The last `<.` is the one tried.
		int occurrence = (int)entry.source.count("<.") - 1;
		int got = definition_line(proj, position_of(entry.source, "<.", occurrence, 2));
		assert(got == entry.root_line, "%s\njoins the declaration on line %d, c3c on %d", entry.source, got, entry.root_line);
	}
}

fn void a_declaration_takes_the_parameters_of_its_group() @test
{
	String source = "module foo <Type>;\nconst Type FOO = 1;\nstruct Foo\n{\n\tType x;\n}\nmodule foo;\nstruct Baz <.FOO>\n{\n\tType[] t;\n\tFoo f;\n}\nmodule app;\nimport foo;\nfn void main()\n{\n\tfoo::Baz{int} b;\n\tb.t;\n\tb.f.x;\n}\n";
	LspProject* proj = open(source);
	defer close(proj);
	Uri doc = uri::from_file_path(tmem, PATH);
	test::eq(proj.workspace.get_diagnostics(PATH).len, 0);
	String type_hover = hover::hover(proj, doc, position_of(source, "Type[] t", 0, 1))!!;
	assert(type_hover.contains("type Type"), "%s", type_hover);
	// A member of the group named without arguments is the same instance.
	String slice_hover = hover::hover(proj, doc, position_of(source, "b.t", 0, 2))!!;
	assert(slice_hover.contains("int[] t"), "%s", slice_hover);
	String member_hover = hover::hover(proj, doc, position_of(source, "b.f.x", 0, 4))!!;
	assert(member_hover.contains("int x"), "%s", member_hover);
	test::eq(labels(proj, position_of(source, "b.t", 0, 2)), "t f");
	test::eq(labels(proj, position_of(source, "Type[] t", 0, 2)), "typeid untypedlist Type");

	// The name in `<.FOO>` is a use of `FOO`.
	LspLocation[] uses = references::find_references(proj, doc, position_of(source, "FOO"), { .includeDeclaration = true })!!;
	test::eq(uses.len, 2);
	test::eq(uses[1].range.start.line, 7);
	assert(@ok(rename::prepare_rename(proj, doc, position_of(source, "<.FOO", 0, 2))));
}

fn void a_module_section_joins_a_group() @test
{
	String source = "module foo <Type>;\nstruct Foo\n{\n\tType a;\n}\n\nmodule foo <.Foo>;\nstruct Baz\n{\n\tFoo f;\n\tType c;\n}\n\nmodule app;\nimport foo;\nfn void main()\n{\n\tfoo::Baz{int} z;\n\tz.c;\n\tz.f.a;\n}\n";
	LspProject* proj = open(source);
	defer close(proj);
	Uri doc = uri::from_file_path(tmem, PATH);
	test::eq(definition_line(proj, position_of(source, "<.Foo", 0, 2)), 1);
	String value_hover = hover::hover(proj, doc, position_of(source, "z.c", 0, 2))!!;
	assert(value_hover.contains("int c"), "%s", value_hover);
	String member_hover = hover::hover(proj, doc, position_of(source, "z.f.a", 0, 4))!!;
	assert(member_hover.contains("int a"), "%s", member_hover);
}

fn void the_root_may_be_in_another_file() @test
{
	LspProject* proj = open("module foo;\nstruct Baz <.Foo>\n{\n\tFoo f;\n\tType b;\n}\n");
	defer close(proj);
	proj.workspace.process_file("/virtual/root.c3", "module foo;\nstruct Foo <Type>\n{\n\tType a;\n}\n");
	LspLocation[] found = definition::goto_definition(proj, uri::from_file_path(tmem, PATH), { 1, 14 })!!;
	test::eq(found.len, 1);
	assert(found[0].uri.ends_with("root.c3"), "%s", found[0].uri);
}

fn void completion_after_the_dot_offers_the_roots_of_the_module() @test
{
	String source = "module foo <Type>;\nconst Type FOO = 1;\nstruct Foo { Type x; }\nmodule foo;\nstruct Plain { int p; }\nfn Type get(Type t) <Type> => t;\nstruct Baz <.Foo> { Type b; }\nstruct Qux <.F> { Type c; }\nconst SIZE <.> = 1;\n";
	LspProject* proj = open(source);
	defer close(proj);
	test::eq(labels(proj, position_of(source, "<.F>", 0, 3)), "FOO Foo");
	test::eq(labels(proj, position_of(source, "<.>", 0, 2)), "FOO Foo get");
}

fn void a_root_function_is_highlighted_as_one() @test
{
	String source = "module foo;\nfn Type get(Type t) <Type> => t;\nconst SIZE <.get> = Type::size;\nmodule foo <.get>;\nconst S2 = 1;\n";
	LspProject* proj = open(source);
	defer close(proj);
	SemanticTokensResult tokens = semantic_tokens::compute_semantic_tokens(proj, uri::from_file_path(tmem, PATH))!!;
	int functions;
	uint line;
	uint column;
	for (sz idx = 0; idx + 4 < tokens.data.len; idx += 5)
	{
		column = tokens.data[idx] ? tokens.data[idx + 1] : column + tokens.data[idx + 1];
		line += tokens.data[idx];
		bool is_root_name = (line == 2 && column == 13) || (line == 3 && column == 13);
		if (is_root_name && semantic_tokens::get_token_types()[tokens.data[idx + 3]] == "function") functions++;
	}
	test::eq(functions, 2);
}

fn void a_generic_global_takes_its_arguments() @test
{
	String source = "module foo;\nstruct Foo <Type> { Type x; }\nType a, b <.Foo>;\n\nmodule bar <Type>;\nType g;\n\nmodule app;\nimport foo, bar;\nstruct Point { int px; int py; }\n\nfn void main()\n{\n\tfoo::a{Point}.px = 1;\n\tfoo::b{Point}.py = 1;\n\tbar::g{Point}.px = 1;\n}\n";
	LspProject* proj = open(source);
	defer close(proj);
	foreach (access : (String[]){ "a{Point}.", "b{Point}.", "g{Point}." })
	{
		test::eq(labels(proj, position_of(source, access, 0, (int)access.len)), "px py");
	}
	String member_hover = hover::hover(proj, uri::from_file_path(tmem, PATH), position_of(source, "b{Point}.py", 0, 9))!!;
	assert(member_hover.contains("int py"), "%s", member_hover);
}
