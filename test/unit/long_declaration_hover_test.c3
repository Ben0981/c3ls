module lsp::long_declaration_hover_test @test;
import analyzer, lsp, uri;

const String TABLE_PATH = "/virtual/long_table.c3";

macro String table_source(int count)
{
	DString src;
	src.tinit();
	src.appendf("module app;\nconst char[%d] TABLE = {\n", count);
	for (int row = 0; row < count / 16; row++)
	{
		src.append("    ");
		for (int col = 0; col < 16; col++) src.appendf("0x%02x,", (row * 16 + col) & 0xff);
		src.append("\n");
	}
	src.append("};\n");
	return src.str_view();
}

fn void long_declaration_hover_shows_its_ends()
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(TABLE_PATH, table_source(4096));
	Uri u = uri::from_file_path(tmem, TABLE_PATH);
	int name_column = "const char[4096] ".len;

	String hover_text = hover::hover(&proj, u, { .line = 1, .character = name_column })!!;
	assert(hover_text.len < 1024, "hover is %d bytes", hover_text.len);
	assert(hover_text.contains("const char[4096] TABLE = {\n    0x00,0x01,"), "head: %s", hover_text);
	assert(hover_text.contains("\n...\n"), "no elision: %s", hover_text);
	assert(hover_text.contains("0xfe,0xff,\n}"), "tail: %s", hover_text);

	SourceFile* sf = proj.workspace.get_source_file_by_path(u.path)!!;
	Node* decl = query::node_at(sf, { 1, name_column })!!;
	while (decl.kind != VAR_DECL) decl = query::ancestors_of(sf, decl)[^2];
	String one_line = declaration::text(proj.workspace.ctx, decl, true);
	assert(one_line.len < 1024 && !one_line.contains("\n") && one_line.contains(" ... "), "single line: %s", one_line);
}

fn void short_declaration_hover_stays_whole()
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file(TABLE_PATH, table_source(32));
	Uri u = uri::from_file_path(tmem, TABLE_PATH);

	String hover_text = hover::hover(&proj, u, { .line = 1, .character = "const char[32] ".len })!!;
	assert(!hover_text.contains("..."), "elided: %s", hover_text);
	assert(hover_text.contains("0x1f"), "last element missing: %s", hover_text);
}
