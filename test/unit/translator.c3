module lsp::translator @test;

import std::collections::object;
import std::io;
import lsp;
import lsp::server;

fn void encode_message()
{
	LspResponse{Object*} response = {
		.jsonrpc = "2.0",
		.id = object::new_int(tmem, 1),
	};
	String actual = translator::encode(response, tmem);
	assert(actual.contains(`"jsonrpc":"2.0"`));
	assert(actual.contains(`"id":1`));
	assert(actual.starts_with("Content-Length:"));
}

fn void decode_message()
{
	String body = `{"jsonrpc":"2.0","method":"initialize","id":42,"params":{"processId":123}}`;
	LspMessage actual = translator::decode(mem, body)!!;
	defer actual.free();

	assert(actual.rpc == "2.0");
	assert(actual.method == INITIALIZE);
	assert(actual.id);
	assert(actual.id.i == 42);
	assert(actual.params.initialize.process_id.value()!! == 123);
}

fn void string_id_is_echoed()
{
	String body = `{"jsonrpc":"2.0","method":"shutdown","id":"req-7"}`;
	LspMessage actual = translator::decode(mem, body)!!;
	defer actual.free();
	assert(actual.id && actual.id.is_string() && actual.id.s == "req-7");

	LspResponse{Object*} response = { .jsonrpc = "2.0", .id = actual.id };
	assert(translator::encode(response, tmem).contains(`"id":"req-7"`));
}
