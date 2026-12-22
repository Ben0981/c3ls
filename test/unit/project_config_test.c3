module lsp::project_config_test @test;

import lsp;
import lsp::core;
import lsp::core::config;
import std::io;
import uri;

macro LspProject* load_project(String json, String filename = "project.json")
{
	Path root = path::temp_directory(tmem)!!.tappend("c3_ls_project_config_test")!!;
	(void)path::rmtree(root);
	(void)path::mkdir(root, recursive: true);
	file::save(root.tappend(filename)!!, json)!!;
	LspProject* proj = alloc::new(tmem, LspProject);
	proj.init(tmem);
	config::load(proj, root, tmem);
	(void)path::rmtree(root);
	return proj;
}

fn void project_json_keys_are_loaded()
{
	LspProject* proj = load_project(`{
		// project.json allows comments and trailing commas
		"sources": [ "src/**" ],
		"test-sources": [ "test/**" ],
		"dependencies": [ "base" ],
		"features": [ "F" ],
		"warnings": [ "no-unused" ],
		"targets": {
			"app": {
				"type": "executable",
				"sources-override": [ "app/**" ],
				"test-sources-override": [ "app_test/**" ],
				"features": [ "LSP_TARGET" ],
				"dependencies-override": [ "sdl" ],
				"dependency-search-paths-override": [ "vendor" ],
			},
			"tool": {
				"sources": [ "tool/**" ],
				"test-sources": [ "tool_test/**" ],
				"features": [ "T" ],
				"dependencies": [ "extra" ],
				"dependency-search-paths": [ "tool_lib" ],
			},
		},
	}`);
	ProjectConfig conf = proj.config;
	test::eq(conf.sources[0], "src/**");
	test::eq(conf.test_sources[0], "test/**");
	test::eq(conf.dependencies[0], "base");
	test::eq(conf.features[0], "F");
	test::eq(conf.dependency_search_paths.len, 1);
	test::eq(conf.dependency_search_paths[0], "lib");

	TargetConfig app = conf.targets["app"]!!;
	test::eq(app.sources.len, 1);
	test::eq(app.sources[0], "app/**");
	test::eq(app.test_sources.len, 1);
	test::eq(app.test_sources[0], "app_test/**");
	test::eq(app.features.len, 1);
	test::eq(app.features[0], "LSP_TARGET");
	test::eq(app.dependencies.len, 1);
	test::eq(app.dependencies[0], "sdl");
	test::eq(app.dependency_search_paths.len, 1);
	test::eq(app.dependency_search_paths[0], "vendor");

	TargetConfig tool = conf.targets["tool"]!!;
	test::eq(tool.sources.len, 2);
	test::eq(tool.sources[0], "src/**");
	test::eq(tool.sources[1], "tool/**");
	test::eq(tool.test_sources.len, 2);
	test::eq(tool.test_sources[0], "test/**");
	test::eq(tool.test_sources[1], "tool_test/**");
	test::eq(tool.features[0], "T");
	test::eq(tool.dependencies.len, 2);
	test::eq(tool.dependencies[0], "base");
	test::eq(tool.dependencies[1], "extra");
	test::eq(tool.dependency_search_paths.len, 2);
	test::eq(tool.dependency_search_paths[0], "lib");
	test::eq(tool.dependency_search_paths[1], "tool_lib");
}

fn void empty_override_replaces_project_sources()
{
	LspProject* proj = load_project(`{
		"sources": [ "src/**" ],
		"test-sources": [ "test/**" ],
		"targets": {
			"web": {
				"sources-override": [],
				"sources": [ "web/**" ],
				"test-sources-override": [],
			},
		},
	}`);
	TargetConfig web = proj.config.targets["web"]!!;
	test::eq(web.sources.len, 1);
	test::eq(web.sources[0], "web/**");
	test::eq(web.test_sources.len, 0);
}

fn void c3c_target_is_the_only_one_building_the_file()
{
	LspProject* proj = load_project(`{
		"sources": [ "src/**" ],
		"test-sources": [ "test/**" ],
		"targets": {
			"app": {},
			"web": { "sources-override": [ "src/web/**" ], "test-sources-override": [] },
			"tool": { "sources-override": [], "test-sources-override": [], "sources": [ "tool/**" ] },
		},
	}`);
	Path root = path::tnew(proj.config.root_path)!!;
	test::eq(proj.get_c3c_target((String)root.tappend("src/main.c3")!!), "app");
	test::eq(proj.get_c3c_target((String)root.tappend("test/main_test.c3")!!), "app");
	test::eq(proj.get_c3c_target((String)root.tappend("tool/gen.c3")!!), "tool");
	test::eq(proj.get_c3c_target((String)root.tappend("src/web/page.c3")!!), "");
}

fn void project_json5_is_loaded()
{
	LspProject* proj = load_project(`{ "sources": [ "src5/**" ] }`, "project.json5");
	test::eq(proj.config.sources[0], "src5/**");
}

fn void project_json5_takes_precedence_over_project_json()
{
	Path root = path::temp_directory(tmem)!!.tappend("c3_ls_project_config_json5_test")!!;
	(void)path::rmtree(root);
	(void)path::mkdir(root, recursive: true);
	defer (void)path::rmtree(root);
	file::save(root.tappend("project.json")!!, `{ "sources": [ "json/**" ] }`)!!;
	file::save(root.tappend("project.json5")!!, `{ "sources": [ "json5/**" ] }`)!!;

	LspProject* proj = alloc::new(tmem, LspProject);
	proj.init(tmem);
	config::load(proj, root, tmem);
	test::eq(proj.config.sources[0], "json5/**");
}

fn void project_json5_marks_project_root()
{
	Path root = path::temp_directory(tmem)!!.tappend("c3_ls_project_root_json5_test")!!;
	(void)path::rmtree(root);
	(void)path::mkdir(root.tappend("src")!!, recursive: true);
	defer (void)path::rmtree(root);
	file::save(root.tappend("project.json5")!!, `{}`)!!;

	test::eq(core::find_enclosing_project_root(uri::from_file_path(tmem, (String)root.tappend("src/a.c3")!!).path)!!, uri::from_file_path(tmem, (String)root).path);
}

fn void explicit_dependency_search_paths_replace_the_default()
{
	LspProject* proj = load_project(`{ "dependency-search-paths": [ "libs", "more" ] }`);
	test::eq(proj.config.dependency_search_paths.len, 2);
	test::eq(proj.config.dependency_search_paths[1], "more");
}

fn void dependency_paths_load_as_library_names()
{
	LspProject* proj = load_project(`{
		"dependencies": [
			"plain",
			"ns/bare",
			"ns/versioned@1.0.0",
			"ns/checked@1.0.0:0123456789abcdef0123456789ABCDEF0123456789abcdef0123456789ABCDEF",
			"group/sub/nested@v2",
			"https://example.org:ns/remote",
			"https://user@example.org:8080/registry:ns/full@1.0-rc+1:0123456789abcdef0123456789ABCDEF0123456789abcdef0123456789ABCDEF",
			"ns/",
		],
		"targets": {
			"app": { "type": "executable", "dependencies": [ "ns/added@2" ] },
			"tool": { "type": "executable", "dependencies-override": [ "ns/replaced@3" ] },
		},
	}`);
	String[] expected = { "plain", "bare", "versioned", "checked", "nested", "remote", "full", "" };
	test::eq(proj.config.dependencies.len, expected.len);
	foreach (idx, name : expected) test::eq(proj.config.dependencies[idx], name);

	TargetConfig app = proj.config.targets["app"]!!;
	test::eq(app.dependencies.len, expected.len + 1);
	test::eq(app.dependencies[2], "versioned");
	test::eq(app.dependencies[^1], "added");

	TargetConfig tool = proj.config.targets["tool"]!!;
	test::eq(tool.dependencies.len, 1);
	test::eq(tool.dependencies[0], "replaced");
}

fn void reloading_config_frees_previous_one()
{
	Path root = path::temp_directory(tmem)!!.tappend("c3_ls_project_config_reload_test")!!;
	(void)path::rmtree(root);
	(void)path::mkdir(root, recursive: true);
	defer (void)path::rmtree(root);
	file::save(root.tappend("project.json")!!, `{ "sources": [ "src/**" ], "features": [ "F" ], "dependencies": [ "ns/base@1" ], "targets": { "app": { "dependencies": [ "ns/own@1" ], "dependencies-override": [ "ns/other@1" ], "sources-override": [ "app/**" ], "test-sources-override": [], "sources": [ "x/**" ] } } }`)!!;

	LspProject proj;
	config::load(&proj, root, mem);
	config::load(&proj, root, mem);
	proj.config.free(mem);
}
