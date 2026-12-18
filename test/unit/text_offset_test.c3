module lsp::text_offset_test;
import lsp, analyzer, uri;

fn void characters_count_utf16_units() @test
{
	// `é` is one UTF-16 unit and two bytes; the emoji two units and four bytes.
	String text = "module app;\nString s = \"é😀x\";\n";
	test::eq(utils::compute_byte_offset(text, 1, 15), text.index_of_char('x')!!);
	test::eq(utils::compute_byte_offset(text, 1, 100), text.len - 1);
	test::eq(utils::compute_byte_offset(text, 5, 0), text.len);
}

fn void member_access_after_unbalanced_brackets_of_other_kinds() @test
{
	// Half-typed brackets of another kind inside the call must not end it early: the base is the call.
	foreach (body : (String[]){ "int y = g(a[1]).", "g(a[).", "g(a])." })
	{
		String src = string::tformat("module t;\nstruct Sx { int x; }\nfn Sx g(int v) => {};\nfn void f(int[2] a)\n{\n\t%s\n}\n", body);
		LspProject proj;
		proj.init(mem);
		defer proj.free();
		proj.workspace.process_file("/virtual/start.c3", src);
		bool found;
		foreach (item : completion::resolve(&proj, uri::from_file_path(tmem, "/virtual/start.c3"), { 5, body.len + 1 })!!)
		{
			if (item.label == "x") found = true;
		}
		assert(found, "%s", body);
	}
}
