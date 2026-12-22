module lsp::core;
import std::collections, std::io, uri, lsp, analyzer;

struct ProjectManager
{
	HashMap{String, LspProject*} projects;
	LspProject default_project;
	LspProject* active_project;
	Allocator allocator;
	<* Owns the stdlib files every project borrows. *>
	AnalyzerContext* shared_files;
}

fn void ProjectManager.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.projects.init(allocator);
	self.shared_files = context::create(allocator);
	self.default_project.init(allocator, self.shared_files);
	self.active_project = null;
}

fn void ProjectManager.free(&self)
{
	self.projects.@each(; root, proj)
	{
		proj.free();
		alloc::free(self.allocator, proj);
	};
	self.projects.free();
	self.default_project.free();
	// Last: projects borrow its files.
	if (self.shared_files) context::free(self.shared_files);
	*self = {};
}

<*
 Runs `body` for the default project and then every project with a root.
*>
macro void ProjectManager.@each_project(&self; @body(LspProject* project))
{
	@body(&self.default_project);
	self.projects.@each(; root, proj)
	{
		if (proj) @body(proj);
	};
}

<*
 Checks if a directory contains project.json5, project.json or manifest.json.
*>
fn bool is_project_root_dir(Path dir)
{
	String dir_clean = dir.trim_right("/\\");
	foreach (name : config::CONFIG_NAMES)
	{
		if (file::exists(string::tformat("%s/%s", dir_clean, name))) return true;
	}
	return false;
}

<*
 Walks up ancestor directories from file_path to find the nearest directory containing
 project.json5, project.json or manifest.json. Returns it in the form of file keys.
*>
fn String? find_enclosing_project_root(String file_path)
{
	if (!file_path) return NOT_FOUND~;
	Path dir = path::tnew(file_path)!;
	if (!path::is_dir(dir)) dir = dir.parent()!;

	while (dir)
	{
		if (is_project_root_dir(dir)) return uri::normalize_path(tmem, dir);
		Path? parent = dir.parent();
		if (catch parent) break;
		dir = parent;
	}

	return NOT_FOUND~;
}

<*
 The project rooted at `root`, a file key, created from its config when it is not registered yet.
 @param [&inout] self
*>
fn LspProject* register_project(ProjectManager* self, String root) @local
{
	if (try registered = self.projects.get(root)) return registered;
	LspProject* proj = alloc::new(self.allocator, LspProject);
	proj.init(self.allocator, self.shared_files);
	config::load(proj, root, self.allocator);
	self.projects.set(root, proj);
	log::info("Registered project root: %s", root);
	return proj;
}

<*
 Moves the documents the editor opened in the default project under `root` that `proj` builds to it,
 with their text, so their edits keep reaching the editor's copy.
 @param [&inout] self
*>
fn void adopt_open_documents(ProjectManager* self, LspProject* proj, String root)
{
	List{TextDocumentItem} docs;
	docs.tinit();
	List{String} paths;
	paths.tinit();
	self.default_project.files.@each(; path, file)
	{
		if (file.is_open && is_in_dir(path, root) && proj.builds_file(path))
		{
			docs.push(file.document());
			paths.push(path.copy(tmem));
		}
	};
	foreach (path : paths) evict(&self.default_project, path);
	foreach (doc : docs) open_file(proj, doc, is_open: true);
}

<*
 @param [&inout] self
*>
fn void add_workspace_folder(ProjectManager* self, WorkspaceFolder wf)
{
	Uri? folder_uri = uri::parse(tmem, wf.uri);
	if (catch folder_uri) return;

	// Keyed like the roots found on disk: without the trailing '/' of a folder uri, except a filesystem root.
	String root_str = folder_uri.path;
	if (root_str.len > 1 && root_str.ends_with("/") && !root_str.ends_with(":/")) root_str = root_str[:^1];
	Path? root_p = path::tnew(root_str);
	if (catch root_p) return;

	if (is_project_root_dir(root_p))
	{
		register_project(self, root_str);
		return;
	}

	// Shallow scan of immediate subdirectories (depth 1) for project roots
	if (try entries = path::ls(tmem, root_p, no_dirs: false, mask: "", recursive: false))
	{
		foreach (entry : entries)
		{
			Path? sub_p = root_p.tappend(entry);
			if (catch sub_p) continue;
			if (!path::is_dir(sub_p) || !is_project_root_dir(sub_p)) continue;
			register_project(self, uri::normalize_path(tmem, sub_p));
		}
	}
}

<*
 Rebuilds the project rooted at `root` from its rewritten config, keeping the editor's open documents,
 or creates it from a new config. A config that fails to load leaves the previous one in place.
 @param [&inout] self
*>
fn void reload_config(ProjectManager* self, String root)
{
	String key = uri::normalize_path(tmem, root);
	LspProject* proj = self.projects.get(key) ?? null;
	if (!proj)
	{
		// A config created in a folder that was no project yet.
		if (is_project_root_dir(path::tnew(root) ?? (Path)"")) attach_project(self, key);
		return;
	}

	log::info("Reloading project config in %s", root);
	config::load(proj, key, self.allocator);

	List{TextDocumentItem} open_docs;
	open_docs.tinit();
	proj.files.@each(; path, file)
	{
		if (file.is_open) open_docs.push(file.document());
	};

	bool was_initialized = proj.is_initialized;
	proj.reset();
	// Documents the new config no longer builds become free files; free ones it builds join it.
	foreach (doc : open_docs)
	{
		if (proj.builds_file(uri::parse(tmem, doc.uri).path ?? ""))
		{
			open_file(proj, doc, is_open: true);
		}
		else
		{
			initial_process(&self.default_project);
			open_file(&self.default_project, doc, is_open: true);
		}
	}
	adopt_open_documents(self, proj, key);
	if (was_initialized) initial_process(proj);
}

<*
 After the editor closes the shared stdlib file `key`, makes every project that loaded it as a library
 borrow the shared copy again, re-parsing that copy first when the file on disk changed, as by a save.
 @param [&inout] self
*>
fn void reshare_file(ProjectManager* self, String key)
{
	SourceFile*? shared = self.shared_files.files.get(key);
	if (catch shared) return;
	String? disk = (String)file::load_temp(key);
	if (catch disk) return;

	List{LspProject*} borrowers;
	borrowers.tinit();
	self.@each_project(; LspProject* proj)
	{
		if (proj.drop_copy(key)) borrowers.push(proj);
	};

	// No project borrows the old copy any more.
	if (shared.content != disk) context::parse_and_register(self.shared_files, disk, key);
	shared = self.shared_files.files.get(key)!!;
	foreach (proj : borrowers) context::register_borrowed(proj.workspace.ctx, shared);
}

<*
 Processes every project with a root. The default project waits for a file outside all projects.
 @param [&inout] self
*>
fn void initial_process_all(ProjectManager* self)
{
	self.projects.@each(; root, proj) { initial_process(proj); };
}

fn LspProject* ProjectManager.get_or_create_project_for_path(&self, String file_path)
{
	self.active_project = project_for_path(self, file_path);
	return self.active_project;
}

<*
 The project `file_path` belongs to, attaching the one of an enclosing config not registered yet.
 @param [&inout] self
*>
fn LspProject* project_for_path(ProjectManager* self, String file_path) @local
{
	if (!file_path) return &self.default_project;

	// 1. The project with the longest root that builds the file
	LspProject* best;
	sz best_len;
	self.projects.@each(; root, proj)
	{
		if (root.len > best_len && is_in_dir(file_path, root) && proj.builds_file(file_path))
		{
			best_len = root.len;
			best = proj;
		}
	};
	if (best) return best;

	// 2. A project that already loaded the file, as its stdlib or a dependency, keeps it: the one
	// the editor opened it in, so its edits reach one copy; else the active one, as after a
	// go-to-definition from it; else any.
	self.projects.@each(; root, proj)
	{
		if (try file = proj.files.get(file_path) && file.is_open) return proj;
	};
	LspProject* active = self.active_project;
	if (active && active != &self.default_project && active.files.has_key(file_path)) return active;
	self.projects.@each(; root, proj)
	{
		if (proj.files.has_key(file_path)) return proj;
	};

	// 3. The project of the nearest enclosing project.json5 / project.json / manifest.json
	if (try root = find_enclosing_project_root(file_path))
	{
		LspProject* proj = self.projects.get(root) ?? attach_project(self, root);
		if (proj.builds_file(file_path)) return proj;
	}

	initial_process(&self.default_project);
	return &self.default_project;
}

<*
 Registers the project rooted at `root`, a file key, moves the editor's documents it builds to it and processes it.
 @param [&inout] self
*>
fn LspProject* attach_project(ProjectManager* self, String root) @local
{
	LspProject* proj = register_project(self, root);
	adopt_open_documents(self, proj, root);
	initial_process(proj);
	return proj;
}

fn LspProject* ProjectManager.get_or_create_project_for_uri(&self, Uri file_uri)
{
	return self.get_or_create_project_for_path(file_uri.path);
}

fn LspProject* ProjectManager.get_active_project(&self)
{
	return self.active_project ?: &self.default_project;
}

<*
 @param [&inout] self
*>
fn void update_all(ProjectManager* self)
{
	self.@each_project(; LspProject* proj)
	{
		if (proj.process_queue.len()) update(proj);
	};
}

<*
 Analyzes one stale file of any project again. Returns whether there was one.
 @param [&inout] self
*>
fn bool analyze_next_stale_in_projects(ProjectManager* self)
{
	bool analyzed;
	self.@each_project(; LspProject* proj)
	{
		if (!analyzed) analyzed = analyze_next_stale(proj);
	};
	return analyzed;
}

<*
 @param [&inout] self
*>
fn void analyze_all_stale_in_projects(ProjectManager* self)
{
	self.@each_project(; LspProject* proj)
	{
		analyze_all_stale(proj);
	};
}
