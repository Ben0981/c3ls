module lsp::core::config;
import std::collections, std::encoding::json, std::io;

const String MANIFEST_CONFIG_NAME = "manifest.json";
<* Files that make a directory a project root: project files in c3c's lookup order, then a library manifest. *>
const String[] CONFIG_NAMES = { "project.json5", "project.json", MANIFEST_CONFIG_NAME };

<*
 Whether `path` names one of `CONFIG_NAMES`.
*>
fn bool is_project_config_file(String path) => array::contains(CONFIG_NAMES, path.file_tbasename() ?? "");

<*
 A build target. Its lists are those c3c uses: the `-override` list when present (even empty),
 else the project's, followed by the target's own entries. `features` holds only the target's
 own, which c3c adds to the project's.
*>
struct TargetConfig
{
	String[] sources;
	String[] test_sources;
	String[] dependencies;
	String[] dependency_search_paths;
	String[] features;
}

struct ProjectConfig
{
	String root_path;
	String[] sources;
	String[] test_sources;
	String[] dependency_search_paths;
	String[] dependencies;
	String[] features;
	HashMap{String, TargetConfig} targets;
}

fn void ProjectConfig.free(&self, Allocator allocator) => object::recursively_free{ProjectConfig}(allocator, self);

struct ProjectFile @local
{
	String[] sources;
	String[] test_sources @Json("test-sources");
	String[] dependency_search_paths @Json("dependency-search-paths");
	String[] dependencies;
	String[] features;
	HashMap{String, TargetFile} targets;
}

<*
 A target as written in project.json. An `-override` key is a pointer so that an absent key and
 an empty list differ.
*>
struct TargetFile @local
{
	String[] sources;
	String[]* sources_override @Json("sources-override");
	String[] test_sources @Json("test-sources");
	String[]* test_sources_override @Json("test-sources-override");
	String[] dependencies;
	String[]* dependencies_override @Json("dependencies-override");
	String[] dependency_search_paths @Json("dependency-search-paths");
	String[]* dependency_search_paths_override @Json("dependency-search-paths-override");
	String[] features;
}

<*
 The list c3c builds a target from: `override` if present, else `base`, followed by `own`.
*>
fn String[] resolve_target_list(Allocator allocator, String[] base, String[]* override, String[] own) @local
{
	String[] inherited = override ? *override : base;
	String[] list = alloc::new_array(allocator, String, inherited.len + own.len);
	foreach (idx, entry : inherited) list[idx] = entry.copy(allocator);
	foreach (idx, entry : own) list[inherited.len + idx] = entry.copy(allocator);
	return list;
}

<*
 Replaces each dependency, a plain name or`[<url>:]<namespace>/<name>[@<version>][:<checksum>]`, with its library name.
*>
fn void reduce_to_library_names(Allocator allocator, String[] dependencies) @local
{
	foreach (idx, dependency : dependencies)
	{
		if (try last_slash = dependency.rindex_of_char('/'))
		{
			String name = dependency[last_slash + 1..];
			sz name_len = name.index_of_char('@') ?? name.len;
			dependencies[idx] = name[:name_len].copy(allocator);
			dependency.free(allocator);
		}
	}
}

struct ManifestConfig
{
	String provides;
}

fn void load(LspProject* lsp_project, String root, Allocator allocator)
{
	Path? root_path = path::tnew(root);
	if (catch root_path)
	{
		log::error("Invalid project root: %s", root);
		return;
	}

	String filename;
	foreach (name : CONFIG_NAMES)
	{
		if (path::exists(root_path.tappend(name) ?? (Path)""))
		{
			filename = name;
			break;
		}
	}
	if (!filename.len)
	{
		log::error("No project.json5, project.json or manifest.json found in root.");
		return;
	}
	bool found_project = filename != MANIFEST_CONFIG_NAME;
	Path config_path = root_path.tappend(filename) ?? (Path)"";

	String? json_content = (String)file::load_temp(config_path);
	if (catch json_content)
	{
		log::error("Failed to load config file: %s", config_path);
		return;
	}

	ProjectFile? parsed = json::unmarshal(allocator, json_content, ProjectFile);
	if (catch err = parsed)
	{
		log::error("Failed to parse %s (%s)", filename, err);
		return;
	}
	ProjectFile file = parsed;
	defer object::recursively_free{ProjectFile}(allocator, &file);

	ProjectConfig conf;
	if (!found_project)
	{
		log::info("Found manifest in root.");
		conf.sources = file.sources;
		file.sources = {};
	}
	else
	{
		log::info("Found %s at (%s)", filename, config_path);
		if (file.dependency_search_paths.len == 0)
		{
			file.dependency_search_paths = alloc::new_array(allocator, String, 1);
			file.dependency_search_paths[0] = "lib".copy(allocator);
		}
		reduce_to_library_names(allocator, file.dependencies);
		conf = {
			.sources = file.sources,
			.test_sources = file.test_sources,
			.dependency_search_paths = file.dependency_search_paths,
			.dependencies = file.dependencies,
			.features = file.features,
		};
		conf.targets.init(allocator);
		file.targets.@each_entry(; entry)
		{
			TargetFile* target = &entry.value;
			reduce_to_library_names(allocator, target.dependencies);
			if (target.dependencies_override) reduce_to_library_names(allocator, *target.dependencies_override);
			conf.targets[entry.key] = {
				.sources = resolve_target_list(allocator, conf.sources, target.sources_override, target.sources),
				.test_sources = resolve_target_list(allocator, conf.test_sources, target.test_sources_override, target.test_sources),
				.dependencies = resolve_target_list(allocator, conf.dependencies, target.dependencies_override, target.dependencies),
				.dependency_search_paths = resolve_target_list(allocator, conf.dependency_search_paths, target.dependency_search_paths_override, target.dependency_search_paths),
				.features = target.features,
			};
			target.features = {};
		};
		file.sources = {};
		file.test_sources = {};
		file.dependency_search_paths = {};
		file.dependencies = {};
		file.features = {};
	}

	conf.root_path = root_path.copy(allocator);
	lsp_project.config.free(allocator);
	lsp_project.config = conf;
	log::info("Set config.root_path: %s", conf.root_path);
}
