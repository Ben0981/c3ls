module reparse_tests @test;

import parser_tests;

import analyzer::parser;
import analyzer::core;
import std::io;
import std::collections::list;
import std::io::file;
import std::io::path;

fn void reparsing_simple()
{
	String source_code = `
		module hello;
        
        fn void greet() {}
        fn void old_function() {}
	`;

	String source_code_2 = `
        module helloo;
        
        fn void greet() {}
        fn void new_function() {}
    `;

	AnalyzerContext* context = context::create(tmem);
	bool success = context::process(context, source_code, "test");
	test::eq(success, true);

	Module* mod = context.modules.get("hello")!!;
	test::ne(mod, null);
	success = context::process(context, source_code_2, "test");

	Module* mod2 = context.modules.get("helloo")!!;
	test::ne(mod2, null);
}

fn void multi_reparsing()
{
	String source_code = `
		module hello;
        
        fn void greet() {}
        fn void old_function() {}
	`;

	AnalyzerContext* context = context::create(tmem);
	bool success = context::process(context, source_code, "test");
	test::eq(success, true);

	Module* mod = context.modules.get("hello")!!;

	for (int i = 0; i < 99; i++)
	{
		success = context::process(context, source_code, "test");
		test::eq(success, true);
		mod = context.modules.get("hello")!!;
		foreach (node : mod.nodes)
		{
			test::eq(node.flags.has_error, false);
		}
	}
}

fn void reparsing_keeps_memory_constant()
{
	const String SOURCE = "module app;\nstruct Box { int value; }\nfn int Box.get(&self) => self.value;\nfn int area(int side) => side * side;\nmacro twice(x) => x * 2;\n$featdef FAST;\nattrdef @Hot = @inline;\n";
	AnalyzerContext* ctx = context::create(mem);
	defer context::free(ctx);
	context::process(ctx, "module app;\nfn int Box.set(&self) => 1;\n", "other.c3");
	context::process(ctx, SOURCE, "app.c3");
	sz before = anycast(mem, TrackingAllocator)!!.allocated();
	for (int i = 0; i < 200; i++) context::process(ctx, SOURCE, "app.c3");
	test::eq(anycast(mem, TrackingAllocator)!!.allocated(), before);
	assert(ctx.registry.functions.has_key("app::area"));
}
