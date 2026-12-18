module lsp::call_context_test;

import lsp, analyzer;

macro bool is_call(String body)
{
	String text = string::tformat("module t;\nfn void f()\n{\n%s", body);
	AnalyzerContext* context = context::create(tmem);
	context::process(context, text, "call.c3");
	return @ok(query::call_site_at(context.files.get("call.c3")!!, core::location_at(text, text.len)));
}

fn void keywords_are_never_callees() @test
{
	assert(!is_call("\tif (a"));
	assert(!is_call("\tforeach_r (x"));
	assert(!is_call("\tassert(a"));
	assert(!is_call("\tint n = lengthof(a"));
	assert(!is_call("\tbool b = $defined(a"));
}

fn void functions_and_builtins_are_callees() @test
{
	assert(is_call("\tfoo(a"));
	assert(is_call("\tio::printn(a"));
	assert(is_call("\tint m = $$max(a"));
}
