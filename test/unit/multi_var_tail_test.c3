module lsp::multi_var_tail_test;
import lsp, analyzer, uri;

const String PATH = "/virtual/multi_var.c3";

<*
 The global variable `name` of the file, among the variables of every declaration.
*>
fn Node* global_named(LspProject* proj, String name)
{
	SourceFile* sf = proj.workspace.get_source_file_by_path(PATH)!!;
	foreach (stmt : sf.ast.statements)
	{
		for (Node* each = stmt; each && each.kind == VAR_DECL; each = each.as(VarDecl).next)
		{
			if ((each.as(VarDecl).name.get().text ?? "") == name) return each;
		}
	}
	unreachable("no global %s", name);
}

fn void every_variable_takes_what_follows_the_last_name() @test
{
	String source = "module foo;\nstruct Foo <Type> { Type x; }\nType a, b <.Foo>;\nint c, d @if(false);\nint e, f @deprecated;\nint g, h @private;\n";
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, source);
	test::eq(proj.workspace.get_diagnostics(PATH).len, 0);
	foreach (name : (String[]){ "a", "b" }) assert(query::is_generic_decl(proj.workspace.ctx, global_named(&proj, name)), "%s is not generic", name);
	foreach (name : (String[]){ "c", "d" }) assert(cursor::has_attribute(global_named(&proj, name), IF, null), "%s has no @if", name);
	foreach (name : (String[]){ "e", "f" }) assert(cursor::has_attribute(global_named(&proj, name), DEPRECATED, null), "%s is not deprecated", name);
	foreach (name : (String[]){ "g", "h" }) test::eq(global_named(&proj, name).visibility, Visibility.PRIVATE);
}

fn void every_variable_takes_the_section_visibility() @test
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, "module foo @private;\nint a, b, c;\n");
	foreach (name : (String[]){ "a", "b", "c" }) test::eq(global_named(&proj, name).visibility, Visibility.PRIVATE);
}

fn void only_the_last_name_takes_generics_or_attributes() @test
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, "module foo;\nint a @private, b;\n");
	LspDiagnostic[] found = proj.workspace.get_diagnostics(PATH);
	test::eq(found.len, 1);
	test::eq(found[0].message, "Expected ';'");
	test::eq(found[0].range.start.line, 1);
	test::eq(found[0].range.start.character, 14);
}

fn void a_shared_generic_group_is_one_reference() @test
{
	String source = "module foo;\nstruct Foo <Type> { Type x; }\nType a, b <.Foo>;\n";
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, source);
	LspLocation[] uses = references::find_references(&proj, uri::from_file_path(tmem, PATH), { 1, 8 }, { .includeDeclaration = true })!!;
	test::eq(uses.len, 2);
}

fn void every_variable_is_a_declaration_of_its_module() @test
{
	String source = "module foo;\nint y, x;\nmodule app;\nimport foo;\nfn void main()\n{\n\tfoo::x = 1;\n\tfoo::y = 1;\n}\n";
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, source);
	Uri doc = uri::from_file_path(tmem, PATH);
	LspLocation[] found = definition::goto_definition(&proj, doc, { 6, 6 })!!;
	test::eq(found.len, 1);
	test::eq(found[0].range.start.line, 1);
	test::eq(found[0].range.start.character, 7);
	String hover_text = hover::hover(&proj, doc, { 6, 6 })!!;
	assert(hover_text.contains("int x"), "%s", hover_text);
	DString offered;
	offered.tinit();
	foreach (item : completion::resolve(&proj, doc, { 6, 6 }, { .triggerKind = INVOKED })!!) offered.appendf("%s ", item.label);
	assert(offered.str_view().contains("x"), "foo:: offers %s", offered.str_view());
}

fn void hover_shows_the_shared_tail() @test
{
	String source = "module foo;\nstruct Foo <Type> { Type x; }\nType a, b, c <.Foo> @private;\n";
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, source);
	Uri doc = uri::from_file_path(tmem, PATH);
	sz column = 5;
	foreach (name : (String[]){ "a", "b", "c" })
	{
		String hover_text = hover::hover(&proj, doc, { 2, column })!!;
		assert(hover_text.contains(string::tformat("Type %s <.Foo> @private", name)), "%s", hover_text);
		column += 3;
	}
}
