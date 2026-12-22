module lsp::generic_arguments_test;
import lsp, uri;

const String PATH = "/virtual/generic_arguments.c3";

<*
 Every way of naming an instance of a generic: a global, function, constant, function pointer or macro with
 `{Point}`, an alias of one, an alias of that alias, a generic alias, and a function pointer taken with `&`.
*>
const String SOURCE = "module foo;\nstruct Foo <Type> { Type x; }\nType b <.Foo>;\nfn Type get(Type t) <.Foo> => t;\nconst SIZE <.Foo> = Type::size;\nalias Maker <.Foo> = fn Type(Type);\nMaker maker <.Foo>;\nmacro Type twice(Type t) <.Foo> => t;\n\nmodule app;\nimport foo;\nstruct Point { int px; int py; }\nalias pb = foo::b{Point};\nalias gp = foo::get{Point};\nalias pb2 = pb;\nalias g3 <Tp> = foo::get{Tp};\nalias b3 <Tp> = foo::b{Tp};\nalias tw = foo::twice{Point};\n\nfn void main()\n{\n\tfoo::b{Point}.px = 1;\n\tpb.px = 1;\n\tpb2.px = 1;\n\tvar f @safeinfer = &foo::get{Point};\n\tint v1 = f((Point){}).px;\n\tint v2 = foo::get{Point}((Point){}).px;\n\tint v3 = gp((Point){}).px;\n\tvar x @safeinfer = foo::b{Point};\n\tint v4 = x.px;\n\tsz s = foo::SIZE{Point};\n\tint v5 = foo::maker{Point}((Point){}).px;\n\tint v6 = g3{Point}((Point){}).px;\n\tint v7 = b3{Point}.px;\n\tint v8 = foo::twice{Point}((Point){}).px;\n\tint v9 = tw((Point){}).px;\n}\n";

fn void every_instance_has_its_arguments() @test
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, SOURCE);
	Uri doc = uri::from_file_path(tmem, PATH);
	test::eq(proj.workspace.get_diagnostics(PATH).len, 0);
	int checked;
	foreach (line, text : SOURCE.tsplit("\n"))
	{
		sz? member = text.index_of(".px");
		if (catch member) continue;
		String hover_text = hover::hover(&proj, doc, { line, member + 1 }) ?? "";
		assert(hover_text.contains("int px"), "%s: %s", text.trim(), hover_text);
		checked++;
	}
	test::eq(checked, 12);
}

fn void hover_binds_the_written_arguments() @test
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, SOURCE);
	Uri doc = uri::from_file_path(tmem, PATH);
	String[2][*] cases = {
		{ "foo::b{Point}.px", "Point b <.Foo>" },
		{ "foo::get{Point}((", "fn Point get(Point t) <.Foo>" },
		{ "foo::SIZE{Point}", "const SIZE <.Foo> = Point::size" },
		{ "foo::twice{Point}", "macro Point twice(Point t) <.Foo>" },
	};
	foreach (entry : cases)
	{
		sz offset = SOURCE.index_of(entry[0])!! + "foo::".len;
		String before = SOURCE[:offset];
		sz line_start = (before.rindex_of_char('\n') ?? -1) + 1;
		String hover_text = hover::hover(&proj, doc, { before.count("\n"), offset - line_start })!!;
		assert(hover_text.contains(entry[1]), "%s: %s", entry[0], hover_text);
	}
}
