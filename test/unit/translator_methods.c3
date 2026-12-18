module lsp::translator_test @test;

import lsp::translator;
import lsp;
import std::io;

fn void test_decode_did_open()
{
	String body = `{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file:///test.c3","languageId":"c3","version":1,"text":"module foo;"}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == DID_OPEN);
	assert(message.params.did_open.document.uri == "file:///test.c3");
	assert(message.params.did_open.document.language_id == "c3");
	assert(message.params.did_open.document.version == 1);
	assert(message.params.did_open.document.text == "module foo;");
}

fn void test_decode_did_change()
{
	String body = `{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":"file:///test.c3","version":2},"contentChanges":[{"text":"module bar;"}]}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == DID_CHANGE);
	assert(message.params.did_change.document.uri == "file:///test.c3");
	assert(message.params.did_change.document.version == 2);
	assert(message.params.did_change.content_changes.len == 1);
	assert(message.params.did_change.content_changes[0].text == "module bar;");
}

fn void test_decode_did_close()
{
	String body = `{"jsonrpc":"2.0","method":"textDocument/didClose","params":{"textDocument":{"uri":"file:///test.c3"}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == DID_CLOSE);
	assert(message.params.did_close.document.uri == "file:///test.c3");
}

fn void test_decode_hover()
{
	String body = `{"jsonrpc":"2.0","id":10,"method":"textDocument/hover","params":{"textDocument":{"uri":"file:///test.c3"},"position":{"line":5,"character":12}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == HOVER);
	assert(message.id);
	assert(message.id.i == 10);
	assert(message.params.hover.document.uri == "file:///test.c3");
	assert(message.params.hover.position.line == 5);
	assert(message.params.hover.position.character == 12);
}

fn void test_decode_definition()
{
	String body = `{"jsonrpc":"2.0","id":11,"method":"textDocument/definition","params":{"textDocument":{"uri":"file:///test.c3"},"position":{"line":2,"character":4}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == DEFINITION);
	assert(message.id);
	assert(message.id.i == 11);
	assert(message.params.text_document_position.document.uri == "file:///test.c3");
	assert(message.params.text_document_position.position.line == 2);
	assert(message.params.text_document_position.position.character == 4);
}

fn void test_decode_completion()
{
	String body = `{"jsonrpc":"2.0","id":12,"method":"textDocument/completion","params":{"textDocument":{"uri":"file:///test.c3"},"position":{"line":7,"character":1}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == COMPLETION);
	assert(message.id);
	assert(message.id.i == 12);
	assert(message.params.completion.text_document.uri == "file:///test.c3");
	assert(message.params.completion.position.line == 7);
	assert(message.params.completion.position.character == 1);
}

fn void test_decode_signature_help()
{
	String body = `{"jsonrpc":"2.0","id":13,"method":"textDocument/signatureHelp","params":{"textDocument":{"uri":"file:///test.c3"},"position":{"line":8,"character":15}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == HELP);
	assert(message.id);
	assert(message.id.i == 13);
	assert(message.params.signature_help.text_document.uri == "file:///test.c3");
	assert(message.params.signature_help.position.line == 8);
	assert(message.params.signature_help.position.character == 15);
}

fn void test_decode_references()
{
	String body = `{"jsonrpc":"2.0","id":14,"method":"textDocument/references","params":{"textDocument":{"uri":"file:///test.c3"},"position":{"line":3,"character":8},"context":{"includeDeclaration":true}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == REFERENCES);
	assert(message.id);
	assert(message.id.i == 14);
	assert(message.params.references.text_document.uri == "file:///test.c3");
	assert(message.params.references.context.includeDeclaration == true);
}

fn void test_decode_rename()
{
	String body = `{"jsonrpc":"2.0","id":15,"method":"textDocument/rename","params":{"textDocument":{"uri":"file:///test.c3"},"position":{"line":4,"character":6},"newName":"renamed_var"}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == RENAME);
	assert(message.id);
	assert(message.id.i == 15);
	assert(message.params.rename.text_document.uri == "file:///test.c3");
	assert(message.params.rename.newName == "renamed_var");
}

fn void test_decode_semantic_tokens()
{
	String body = `{"jsonrpc":"2.0","id":16,"method":"textDocument/semanticTokens/full","params":{"textDocument":{"uri":"file:///test.c3"}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == FULL);
	assert(message.id);
	assert(message.id.i == 16);
	assert(message.params.semantic_tokens.text_document.uri == "file:///test.c3");
}

fn void test_decode_completion_resolve_with_documentation()
{
	String body = `{"jsonrpc":"2.0","id":17,"method":"completionItem/resolve","params":{"label":"size","kind":10,"documentation":{"kind":"markdown","value":"Size in bytes"}}}`;
	LspMessage message = translator::decode(mem, body)!!;
	defer message.free();

	assert(message.method == COMPLETION_RESOLVE);
	assert(message.params.completion_resolve.label == "size");
	assert(message.params.completion_resolve.documentation.kind == "markdown");
	assert(message.params.completion_resolve.documentation.value == "Size in bytes");
}
