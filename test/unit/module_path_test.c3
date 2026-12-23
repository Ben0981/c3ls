module lsp::module_path_test @test;
import lsp, analyzer::core::arch;

struct PathCase
{
	String what;
	String source;
	String lines;
}

macro void check(PathCase[] cases)
{
	DString wrong;
	wrong.tinit();
	foreach (c : cases)
	{
		String got = local_scope_test::definition_lines(c.source);
		if (got != c.lines) wrong.appendf("\n%s: goes to line `%s`, not `%s`", c.what, got, c.lines);
	}
	assert(!wrong.len(), "%s", wrong);
}

const String ALIASED = "module foo;\nfn int who() => 1;\nstruct Thing { int a; }\nmodule bar;\nfn int who() => 2;\nstruct Thing { int b; }\nmodule app;\nimport foo, bar;\nalias foo = module bar;\n";
const String CHAINED = "module aa;\nfn int who() => 1;\nmodule bb;\nfn int who() => 2;\nmodule app;\nimport aa, bb;\nalias aa = module bb;\nalias cc = module aa;\n";
const String OWN = "module aa;\nfn int who() => 1;\nfn int other() => 1;\nmodule bb;\nimport aa;\nalias bb = module aa;\nfn int who() => 2;\n";
const String TWO_ENVS = "module aa::env;\nfn int first() => 1;\nstruct Thing { int a; }\nmodule bb::env;\nfn int second() => 2;\nstruct Other { int b; }\nmodule app;\nimport aa::env, bb::env;\n";
const String NESTED = "module aa::env;\nfn int who() => 1;\nmodule aa::env::env;\nfn int who() => 2;\nmodule app;\nimport aa::env;\n";
const String GENERIC = "module aa::env;\nstruct Box <Type> { Type a; }\nmodule bb::env;\nstruct Box { int b; }\nmodule app;\nimport aa, bb;\n";
const String AT_NAMES = "module aa::env;\nmacro int @mac() => 1;\nmodule bb::env;\nmacro int mac() => 2;\nmodule app;\nimport aa, bb;\n";
const String SAME_TYPE = "module aa;\nstruct Thing { int a; }\nmodule bb;\nstruct Thing { int b; }\nmodule app;\nimport aa, bb;\nstruct Thing { int c; }\n";

fn void paths_resolve_where_c3c_resolves_them()
{
	PathCase[*] cases = {
		{ "function of an alias named like a module", ALIASED.tconcat("fn int f() => foo::|who();\n"), "4 " },
		{ "type of an alias named like a module", ALIASED.tconcat("fn void f() { foo::|Thing t; }\n"), "5 " },
		{ "alias named like a module", ALIASED.tconcat("fn int f() => f|oo::who();\n"), "8 " },
		{ "import of a module an alias is named like", ALIASED.treplace("import foo,", "import f|oo,"), "0 " },
		{ "alias of a module another alias is named like", CHAINED.tconcat("fn int f() => cc::|who();\n"), "1 " },
		{ "own module before an alias of its name", OWN.tconcat("fn int f() => bb::|who();\n"), "6 " },
		{ "own module as prefix before an alias of its name", OWN.tconcat("fn int f() => b|b::who();\n"), "3 " },
		{ "alias of the own module's name, for what only its target has", OWN.tconcat("fn int f() => bb::|other();\n"), "2 " },
		{ "prefix of a function in the second module it can name", TWO_ENVS.tconcat("fn int f() => e|nv::second();\n"), "3 " },
		{ "prefix of a type in the second module it can name", TWO_ENVS.tconcat("fn void f() { e|nv::Other t; }\n"), "3 " },
		{ "imported module before its sub-module", NESTED.tconcat("fn int f() => env::|who();\n"), "1 " },
		{ "plain type before a generic one", GENERIC.tconcat("fn void f() { env::|Box b; }\n"), "3 " },
		{ "macro with `@`", AT_NAMES.tconcat("fn int f() => env::|@mac();\n"), "1 " },
		{ "macro without `@`", AT_NAMES.tconcat("fn int f() => env::|mac();\n"), "3 " },
		{ "type of another module named like one of its own", SAME_TYPE.tconcat("fn void f() { bb::|Thing t; }\n"), "3 " },
		{ "pointer to a type of another module", SAME_TYPE.tconcat("fn void f() { aa::|Thing* t; }\n"), "1 " },
		{ "field of a type of another module", SAME_TYPE.tconcat("fn int f(bb::Thing t) => t.|b;\n"), "3 " },
	};
	check(&cases);
}

fn void paths_c3c_rejects_resolve_nowhere()
{
	PathCase[*] cases = {
		{ "a module not imported", "module aa;\nfn int who() => 1;\nmodule app;\nfn int f() => aa::|who();\n", "" },
		{ "a type of a module not imported", "module aa;\nstruct Thing { int a; }\nmodule app;\nfn void f() { aa::|Thing t; }\n", "" },
	};
	check(&cases);
}

fn void a_path_two_imported_modules_declare_goes_to_both()
{
	test::eq(local_scope_test::definition_lines(TWO_ENVS.treplace("second", "first").tconcat("fn int f() => env::|first();\n")), "1 4 ");
}

fn void a_path_names_the_module_compiled_for_the_target()
{
	String source = "module aa::env @feat(WIN32);\nfn int who() => 1;\nmodule bb::env @feat(!WIN32);\nfn int who() => 2;\nmodule aa;\nmodule bb;\nmodule app;\nimport aa, bb;\nfn int f() => env::|who();\n";
	test::eq(local_scope_test::definition_lines(source), env::WIN32 ? "1 " : "3 ");
}
