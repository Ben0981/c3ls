module lsp::generic_extension_parse_test;
import lsp;

struct ParseCase
{
	String source;
	<* The diagnostic c3c reports first, at `line` and `column` from 0; empty when it reports none. *>
	String message;
	int line;
	int column;
}

<*
 Diagnostics of `source` as c3ls reports them, one per line as `line:column message`, from 0.
*>
fn String diagnostics_of(String source)
{
	LspProject proj;
	proj.init(mem);
	defer proj.free();
	proj.workspace.process_file("/virtual/generic_extension.c3", source);
	DString out;
	out.tinit();
	foreach (diag : proj.workspace.get_diagnostics("/virtual/generic_extension.c3"))
	{
		out.appendf("%d:%d %s\n", diag.range.start.line, diag.range.start.character, diag.message);
	}
	return out.str_view();
}

fn void generic_extensions_parse_as_c3c_parses_them() @test
{
	ParseCase[*] cases = {
		// From c3c's own tests: every form of `<.name>` it accepts.
		{ "module test;\nstruct Foo <Type> { Type a; }\nstruct Baz <.Foo> { Foo f; Type b; }\nconst SIZE <.Foo> = Type::size;\nalias Ptr  <.Foo> = Type*;\nfn Type get(Type t) <.Foo> => t;\nmacro Type get_macro(Type t) <.Foo> => t;\n", "", 0, 0 },
		{ "module test;\nfn Type get(Type t) <Type> => t;\nconst SIZE <.get> = Type::size;\nmacro Type twice(Type t) <.get> => t + t;\nalias Ptr <Other> = Other*;\nstruct Holder <.Ptr> { Ptr p; }\n", "", 0, 0 },
		{ "module test;\nmacro @m(x) <Type> => x;\nconst X <.@m> = 1;\n", "", 0, 0 },
		{ "module test;\nstruct Foo <Type> @private { Type a; }\nint a, b <.Foo> @private;\n", "", 0, 0 },
		{ "module foo <Type>;\nstruct Foo { Type a; }\n\nmodule foo;\nstruct Bar <.Foo> { Foo f; Type b; }\n\nmodule foo <.Foo>;\nstruct Baz { Bar r; Type c; }\n", "", 0, 0 },
		{ "module test;\nstruct Foo <Type> { Type a; }\nstruct Baz < . Foo > { Type b; }\n", "", 0, 0 },
		// A section's `<.name>` ends with it.
		{ "module foo;\nstruct Foo <Type> { Type a; }\nmodule foo <.Foo>;\nstruct Baz { Type b; }\nmodule foo;\nstruct Qux <.Foo> { Type c; }\n", "", 0, 0 },
		// A function or macro keeps its own `@require`.
		{ "module test;\nstruct Foo <Type> { Type a; }\n<*\n @require Type::size > 1\n*>\nfn void f(Type t) <.Foo> {}\n", "", 0, 0 },
		{ "module test;\nstruct Foo <Type> { Type a; }\nstruct Baz <.> { int b; }\n", "A generic extension must be followed by an identifier, e.g. '<.Foo>' or '<.my_global>'.", 2, 13 },
		{ "module test;\nstruct Foo <Type> { Type a; }\nstruct Baz <.$x> { int b; }\n", "A generic extension must be followed by an identifier, e.g. '<.Foo>' or '<.my_global>'.", 2, 13 },
		// Without a `>`, the body is still read as the body.
		{ "module test;\nstruct Foo <Type> { Type a; }\nstruct Baz <. { int b; }\nfn void main() {}\n", "A generic extension must be followed by an identifier, e.g. '<.Foo>' or '<.my_global>'.", 2, 14 },
		{ "module test;\nstruct Foo <Type> { Type a; }\nstruct Baz <.Foo { Type b; }\n", "Expected the end '>' here", 2, 17 },
		{ "module test;\nstruct Foo <Type> { Type a; }\nstruct Baz <.foo::Foo> { Type b; }\n", "Expected the end '>' here", 2, 16 },
		{ "module test;\nstruct Foo <Type> { Type a; }\nfn void Foo.x(&self) <.Foo> {}\n", "This declaration cannot be generic.", 2, 21 },
		{ "module test;\nstruct Foo <Type> { Type a; }\nfaultdef OOPS <.Foo>;\n", "This declaration cannot be generic.", 2, 14 },
		{ "module test <Type>;\nstruct Foo { Type a; }\nstruct Baz <.Foo> { Type b; }\n", "'<.Foo>' cannot be used inside a generic module.", 2, 11 },
		{ "module foo;\nstruct Foo <Type> { Type a; }\nstruct Bar <Type> { Type a; }\nmodule foo <.Foo>;\nstruct Xa <.Bar> { Type c; }\n", "'<.Bar>' cannot be used inside a module that already uses <.Foo>.", 4, 10 },
		{ "module test;\nstruct Foo <Type> { Type a; }\n<*\n @require Type::size > 1\n*>\nstruct Baz <.Foo> { Type b; }\n", "Generic constraints must be placed on the first declaration of the generic group, not on an extension.", 3, 1 },
		{ "module foo;\nstruct Foo <Type> { Type a; }\nmodule foo <.Foo>;\n<*\n @require Type::size > 1\n*>\nstruct Baz { Type b; }\n", "Generic constraints must be placed on the first declaration of the generic group, not on an extension.", 4, 1 },
		{ "module foo <Type>;\nstruct Foo { Type a; }\n\n<*\n @require Type::size > 1\n*>\nmodule foo <.Foo>;\nstruct Bar { Type b; }\n", "Generic constraints must be placed on the first declaration of the generic group, not on a later extension.", 6, 11 },
	};
	foreach (entry : cases)
	{
		String want = entry.message.len ? string::tformat("%d:%d %s\n", entry.line, entry.column, entry.message) : "";
		String got = diagnostics_of(entry.source);
		assert(got == want, "%s\nreports:\n%s\nc3c reports:\n%s", entry.source, got, want);
	}
}
