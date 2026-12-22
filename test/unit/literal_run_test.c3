module lsp::literal_run_test @test;
import analyzer, lsp, uri;

const String PATH = "/virtual/literal_run.c3";
const String TABLE = "module app;\nconst char[3] TABLE = { 0x12, 0x34, 0x56 };\n";

fn void literal_list_keeps_a_count_instead_of_nodes()
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, TABLE);
	SourceFile* sf = proj.workspace.get_source_file_by_path(uri::from_file_path(tmem, PATH).path)!!;
	Node* list = query::node_at(sf, { 1, 30 })!!;
	test::eq(list.kind, NodeKind.INITIALIZER_LIST_EXPR);
	assert(list.as(InitializerListExpr).literal_count == 3);
	test::eq(list.as(InitializerListExpr).exprs.len, 0);
}

fn void selection_starts_at_the_literal()
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, TABLE);
	Uri u = uri::from_file_path(tmem, PATH);
	SelectionRange[] ranges = selection_ranges::get_selection_ranges(&proj, u, { { .line = 1, .character = 30 } })!!;
	LspRange literal = ranges[0].range;
	test::eq(literal.start.character, 30);
	test::eq(literal.end.character, 34);
	LspRange list = ranges[0].parent.range;
	test::eq(list.start.character, 22);
	test::eq(list.end.character, 42);
}

fn void hover_on_a_literal_stays_empty()
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, TABLE);
	Uri u = uri::from_file_path(tmem, PATH);
	test::eq(hover::hover(&proj, u, { .line = 1, .character = 30 }) ?? "", "");
}

fn void malformed_literal_is_still_reported()
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(PATH, "module app;\nconst char[2] CHARS = { 'a', '\\q' };\n");
	bool reported;
	foreach (diag : proj.workspace.get_diagnostics(PATH))
	{
		if (diag.message.contains("Unsupported escape sequence")) reported = true;
	}
	assert(reported, "missing diagnostic");
}
