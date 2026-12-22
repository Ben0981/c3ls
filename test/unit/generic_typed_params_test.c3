module lsp::generic_typed_params_test;
import analyzer, lsp, uri;

fn bool has_error(LspWorkspace* ws, String path, String needle)
{
	foreach (d : ws.get_diagnostics(path))
	{
		if (d.severity == ERROR && d.message.contains(needle)) return true;
	}
	return false;
}

fn sz error_count(LspWorkspace* ws, String path)
{
	sz count;
	foreach (d : ws.get_diagnostics(path))
	{
		if (d.severity == ERROR) count++;
	}
	return count;
}

fn LspPosition pos_at(String src, String needle, sz offset = 0)
{
	sz index = src.index_of(needle)!!;
	String before = src[:index];
	sz line_start = (before.rindex_of_char('\n') ?? -1) + 1;
	return { .line = before.count("\n"), .character = index - line_start + offset };
}

fn void parses_typed_generic_params_without_errors() @test
{
	String src = `
module test;
import foo;
enum Opt { NONE, ENABLE, DISABLE }
fn void main()
{
	foo::Holder{ENABLE} h;
	foo::Sized{3} s;
	foo::Bar{3} b;
}
module foo <Opt OPTS>;
import test;
struct Holder { int x; }
macro get_opt() => OPTS;
module foo <char SIZE>;
struct Sized { int[SIZE] x; }
module foo <SIZE>;
macro size() => SIZE;
module foo <N>;
struct Bar { int x; }
module foo <char M>;
fn Bar{M} make() => {};
module foo <Type, int A, test::Opt B>;
struct Multi { Type x; int[A] y; }
module foo <int A, C>;
struct Other { int[A] y; }
module foo;
struct Local <ichar VAL> { int[VAL] x; }
macro get_val() <VAL> => VAL;
`;
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/typed_gen.c3", src);
	assert(error_count(&proj.workspace, "/virtual/typed_gen.c3") == 0, "unexpected diagnostics: %d", error_count(&proj.workspace, "/virtual/typed_gen.c3"));
}

fn void reports_generic_param_syntax_and_conflict_errors() @test
{
	String[] bad_sources = {
		"module foo <>; struct Bar { int x; }",
		"module foo <int>; struct Bar { int x; }",
		"module foo <int Type>; struct Bar { int x; }",
		"module foo <int $X>; struct Bar { int x; }",
		"module foo <int $x>; struct Bar { int x; }",
		"module foo <$Type>; struct Bar { int x; }",
		"module foo <Type X, Type>; struct Bar { int x; }",
		"module foo <Type, Type X>; struct Bar { int x; }",
	};
	String[] expected = {
		"The generic parameter list cannot be empty",
		"A constant identifier was expected after the type.",
		"A constant identifier was expected after the type.",
		"A constant identifier was expected after the type.",
		"The generic parameter cannot be a $-prefixed name.",
		"A constant identifier was expected after the type.",
		"The type of a generic parameter cannot be another generic parameter.",
		"The type of a generic parameter cannot be another generic parameter.",
	};
	foreach (i, src : bad_sources)
	{
		LspProject proj;
		proj.init(mem);
		proj.workspace.process_file("/virtual/bad.c3", src);
		assert(has_error(&proj.workspace, "/virtual/bad.c3", expected[i]), "case %d missing error: %s", i, expected[i]);
		proj.free();
	}
}

fn void feat_split_allows_separate_typed_sections() @test
{
	String src = `
module foo <N>;
$featdef SMALL_SIZE;
macro get() => N;
module foo <char N> @feat(SMALL_SIZE);
struct Abc { int x; }
module foo <int N> @feat(!SMALL_SIZE);
struct Def { int x; }
`;
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/feat_split.c3", src);
	assert(error_count(&proj.workspace, "/virtual/feat_split.c3") == 0, "unexpected diagnostics: %d", error_count(&proj.workspace, "/virtual/feat_split.c3"));
}

fn void hover_definition_and_enum_inference_for_typed_param() @test
{
	String src = `module test;
enum Opt { NONE, ENABLE, DISABLE }
module foo <Opt OPTS>;
import test;
macro get_opt() => OPTS;
macro bool is_disabled()
{
	$if OPTS == DISABLE:
		return true;
	$else
		return false;
	$endif
}
`;
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/opt.c3", src);
	Uri u = uri::from_file_path(tmem, "/virtual/opt.c3");

	String h_opts = hover::hover(&proj, u, pos_at(src, "OPTS;"))!!;
	assert(h_opts.contains("Opt OPTS"), "hover OPTS: %s", h_opts);

	String h_disable = hover::hover(&proj, u, pos_at(src, "DISABLE:"))!!;
	assert(h_disable.contains("Opt.DISABLE"), "hover DISABLE: %s", h_disable);

	LspLocation[] def_opts = definition::goto_definition(&proj, u, pos_at(src, "OPTS;"))!!;
	assert(def_opts.len == 1 && def_opts[0].range.start.line == 2);

	LspLocation[] def_type = definition::goto_definition(&proj, u, pos_at(src, "Opt OPTS"))!!;
	assert(def_type.len == 1 && def_type[0].range.start.line == 1);

	DocumentHighlight[] hl = references::highlights(&proj, u, pos_at(src, "OPTS;"))!!;
	assert(hl.len == 3, "highlights: %d", hl.len);
}

fn void sections_with_the_same_parameters_are_separate_groups() @test
{
	String[] sources = {
		"module foo <int X>; struct Aa { int x; }\nmodule foo <int X>; struct Bb { int x; }",
		"module foo <A>; macro get() => A;\nmodule foo <int A>; struct Abc { int x; }\nmodule foo <char A>; struct Def { int x; }",
	};
	foreach (src : sources)
	{
		LspProject proj;
		proj.init(mem);
		defer proj.free();
		proj.workspace.process_file("/virtual/sections.c3", src);
		assert(error_count(&proj.workspace, "/virtual/sections.c3") == 0, "unexpected diagnostics in %s", src);
	}
}

<*
 The type of the `COLOR` read by `get` in `a`, with `colors` and `holder` in other files.
*>
fn Type* color_type(String a)
{
	String colors = "module colors;\nenum Color { RED, GREEN }\n";
	String holder = "module foo <Color COLOR>;\nimport colors;\nstruct Holder { int x; }\n";
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/a.c3", a);
	proj.workspace.process_file("/virtual/colors.c3", colors);
	proj.workspace.process_file("/virtual/holder.c3", holder);
	SourceFile* sf = proj.workspace.get_source_file_by_path(uri::from_file_path(tmem, "/virtual/a.c3").path)!!;
	LspPosition pos = pos_at(a, "COLOR;");
	Location loc = { (int)pos.line, (int)pos.character };
	return query::type_of(proj.workspace.ctx, sf, query::node_at(sf, loc)!!, loc);
}

fn void a_parameter_is_typed_only_by_its_group() @test
{
	// Another section with the same parameter names is another group.
	Type* untyped = color_type("module foo <COLOR>;\nmacro get() => COLOR;\n");
	assert(!untyped, "unexpected type %s", untyped.name);
	Type* joined = color_type("module foo <.Holder>;\nmacro get() => COLOR;\n");
	assert(joined && joined.name == "Color", "expected Color, got %s", joined ? joined.name : "<null>");
}

fn void generic_param_not_duplicated_in_completion_or_locals() @test
{
	String src = `module foo <int SIZE>;
fn int f()
{
	return SIZE;
}
`;
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/comp.c3", src);
	Uri u = uri::from_file_path(tmem, "/virtual/comp.c3");
	sz count;
	foreach (item : completion::resolve(&proj, u, pos_at(src, "SIZE;"))!!)
	{
		if (item.label == "SIZE") count++;
	}
	assert(count == 1, "expected 1 SIZE completion, got %d", count);
}

fn void hover_on_generic_type_param() @test
{
	String src = `module foo <Type, int N>;
struct Holder { Type[N] x; }
`;
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/type_param.c3", src);
	Uri u = uri::from_file_path(tmem, "/virtual/type_param.c3");
	String h_type = hover::hover(&proj, u, pos_at(src, "Type["))!!;
	assert(h_type.contains("type Type"), "hover Type: %s", h_type);
	String h_n = hover::hover(&proj, u, pos_at(src, "N]"))!!;
	assert(h_n.contains("int N"), "hover N: %s", h_n);
}

fn void declaration_generic_const_has_no_section_type() @test
{
	String src = `module foo <int N>;
macro get_val() <VAL> => VAL;
`;
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/decl_const.c3", src);
	SourceFile* sf = proj.workspace.get_source_file_by_path(uri::from_file_path(tmem, "/virtual/decl_const.c3").path)!!;
	LspPosition pos = pos_at(src, "VAL;");
	Location loc = { (int)pos.line, (int)pos.character };
	Type* t = query::type_of(proj.workspace.ctx, sf, query::node_at(sf, loc)!!, loc);
	assert(!t, "unexpected type %s", t.name);
}
