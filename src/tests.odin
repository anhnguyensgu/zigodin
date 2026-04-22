package main

import "core:fmt"
import "core:os"
import "core:testing"

test_dir_counter: int

make_test_dir :: proc(t: ^testing.T, name: string) -> string {
	base, err := os.temp_dir(context.allocator)
	if !testing.expectf(t, err == nil, "temp dir lookup failed: %v", err) {
		return ""
	}
	test_dir_counter += 1
	dir := join_path({base, fmt.tprintf("cagodin-%s-%d", name, test_dir_counter)})
	if path_exists(dir) {
		_ = os.remove_all(dir)
	}
	if dir_err := ensure_dir(dir); !testing.expectf(t, dir_err == "", "failed creating temp dir: %s", dir_err) {
		return ""
	}
	return dir
}

write_text :: proc(t: ^testing.T, path, content: string) {
	err := write_file_string(path, content)
	testing.expectf(t, err == "", "write failed for %s: %s", path, err)
}

must_run_cmd :: proc(t: ^testing.T, cwd: string, args: [dynamic]string) {
	_, err := run_command_ok(args, cwd)
	testing.expectf(t, err == "", "command failed in %s: %s", cwd, err)
}

make_lib_package :: proc(t: ^testing.T, dir, name, version: string) {
	err := create_package(dir, name, true)
	if !testing.expectf(t, err == "", "failed creating lib package: %s", err) {
		return
	}
	manifest, manifest_err := load_manifest(dir)
	if !testing.expectf(t, manifest_err == "", "load manifest failed: %s", manifest_err) {
		return
	}
	manifest.version = version
	save_err := save_manifest(manifest)
	if !testing.expectf(t, save_err == "", "save manifest failed: %s", save_err) {
		return
	}
	lib_file := join_path({dir, manifest.lib_path, "lib.odin"})
	write_text(t, lib_file, fmt.tprintf(`package %s

value :: %d
`, sanitize_identifier(name), 42))
}

make_bin_package :: proc(t: ^testing.T, dir, name: string) {
	err := create_package(dir, name, false)
	testing.expectf(t, err == "", "failed creating bin package: %s", err)
}

make_git_repo :: proc(t: ^testing.T, dir, name, version: string) {
	make_lib_package(t, dir, name, version)
	cmd := make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "init")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "config", "user.email", "test@example.com")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "config", "user.name", "Cagodin Test")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "add", ".")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "commit", "-m", "init")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "tag", fmt.tprintf("v%s", version))
	must_run_cmd(t, dir, cmd)
}

make_modpkg_package :: proc(t: ^testing.T, dir, name, version, package_decl: string) {
	if dir_err := ensure_dir(dir); !testing.expectf(t, dir_err == "", "failed creating mod.pkg package dir: %s", dir_err) {
		return
	}
	write_text(t, join_path({dir, "mod.pkg"}), fmt.tprintf(`{
  "version": "%s",
  "description": "%s"
}
`, version, name))
	write_text(t, join_path({dir, "http.odin"}), fmt.tprintf(`package %s

value :: %d
`, package_decl, 42))
}

make_modpkg_git_repo :: proc(t: ^testing.T, dir, name, version, package_decl: string) {
	make_modpkg_package(t, dir, name, version, package_decl)
	cmd := make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "init")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "config", "user.email", "test@example.com")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "config", "user.name", "Cagodin Test")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "add", ".")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "commit", "-m", "init")
	must_run_cmd(t, dir, cmd)
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "tag", fmt.tprintf("v%s", version))
	must_run_cmd(t, dir, cmd)
}

@(test)
manifest_round_trip :: proc(t: ^testing.T) {
	text := `[package]
name = "app"
version = "0.1.0"

[lib]
path = "src/app"

[[bin]]
name = "app"
path = "cmd/app"

[dependencies]
foo = { git = "https://example.com/foo.git", version = "^1.2.3" }
bar = { package = "corebar", path = "../bar" }
`
	manifest, err := parse_manifest_text(text, "/tmp/app", "/tmp/app/Cagodin.toml")
	if !testing.expectf(t, err == "", "parse manifest failed: %s", err) {
		return
	}
	testing.expect_value(t, manifest.name, "app")
	testing.expect_value(t, manifest.lib_path, "src/app")
	testing.expect_value(t, len(manifest.bins), 1)
	testing.expect_value(t, len(manifest.dependencies), 2)

	serialized := manifest_to_text(manifest)
	round_tripped, parse_err := parse_manifest_text(serialized, manifest.root_dir, manifest.manifest_path)
	if !testing.expectf(t, parse_err == "", "round-trip parse failed: %s", parse_err) {
		return
	}
	testing.expect_value(t, round_tripped.dependencies[0].git, "https://example.com/foo.git")
	testing.expect_value(t, round_tripped.dependencies[1].package_name, "corebar")
}

@(test)
semver_caret_rules :: proc(t: ^testing.T) {
	v1, _ := parse_semver("1.4.2")
	v2, _ := parse_semver("0.3.7")
	v3, _ := parse_semver("0.0.9")
	v4, _ := parse_semver("2.0.0")

	testing.expect(t, semver_matches_constraint(v1, "^1.2.0"))
	testing.expect(t, !semver_matches_constraint(v4, "^1.2.0"))
	testing.expect(t, semver_matches_constraint(v2, "^0.3.0"))
	testing.expect(t, !semver_matches_constraint(v2, "^0.2.0"))
	testing.expect(t, semver_matches_constraint(v3, "^0.0.9"))
}

resolve_graph_path_dependency :: proc(t: ^testing.T) {
	root := make_test_dir(t, "path-resolve")
	defer os.remove_all(root)

	dep_dir := join_path({root, "dep"})
	app_dir := join_path({root, "app"})
	make_lib_package(t, dep_dir, "dep", "0.1.0")
	make_bin_package(t, app_dir, "app")

	app_manifest, err := load_manifest(app_dir)
	if !testing.expectf(t, err == "", "load app manifest failed: %s", err) {
		return
	}
	append(&app_manifest.dependencies, DependencySpec{alias = "dep", path = "../dep"})
	if save_err := save_manifest(app_manifest); !testing.expectf(t, save_err == "", "save app manifest failed: %s", save_err) {
		return
	}

	workspace := WorkspaceContext{
		root_dir = app_dir,
		root_manifest = app_manifest,
		current_package = app_manifest,
	}
	append(&workspace.local_packages, app_manifest)

	graph, graph_err := resolve_graph(app_manifest, workspace, LockFile{version = 1}, true)
	if !testing.expectf(t, graph_err == "", "resolve graph failed: %s", graph_err) {
		return
	}
	testing.expect_value(t, len(graph.packages), 1)
	testing.expect_value(t, graph.packages[0].name, "dep")
	testing.expect_value(t, len(graph.aliases), 1)
	testing.expect_value(t, graph.aliases[0].alias, "dep")
	testing.expect_value(t, graph.lockfile.packages[0].source, "path")
}

@(test)
workspace_local_precedence :: proc(t: ^testing.T) {
	root := make_test_dir(t, "workspace")
	defer os.remove_all(root)

	root_manifest_text := `[workspace]
members = ["liba", "app"]
default-member = "app"
`
	write_text(t, manifest_path_for(root), root_manifest_text)

	lib_dir := join_path({root, "liba"})
	app_dir := join_path({root, "app"})
	make_lib_package(t, lib_dir, "liba", "0.1.0")
	make_bin_package(t, app_dir, "app")

	app_manifest, err := load_manifest(app_dir)
	if !testing.expectf(t, err == "", "load app manifest failed: %s", err) {
		return
	}
	append(&app_manifest.dependencies, DependencySpec{
		alias = "liba",
		git = "https://example.invalid/liba.git",
	})
	if save_err := save_manifest(app_manifest); !testing.expectf(t, save_err == "", "save app manifest failed: %s", save_err) {
		return
	}

	workspace, workspace_err := find_workspace_context(root)
	if !testing.expectf(t, workspace_err == "", "workspace discovery failed: %s", workspace_err) {
		return
	}
	selected, selected_err := select_package(workspace, {})
	if !testing.expectf(t, selected_err == "", "package selection failed: %s", selected_err) {
		return
	}
	graph, graph_err := resolve_graph(selected, workspace, LockFile{version = 1}, false)
	if !testing.expectf(t, graph_err == "", "workspace resolve failed: %s", graph_err) {
		return
	}
	testing.expect_value(t, len(graph.packages), 1)
	testing.expect_value(t, graph.packages[0].source_kind, DependencySourceKind.Workspace)
}

@(test)
command_add_git_dependency_writes_lockfile :: proc(t: ^testing.T) {
	root := make_test_dir(t, "git-add")
	defer os.remove_all(root)

	dep_repo := join_path({root, "gitdep"})
	app_dir := join_path({root, "app"})
	make_git_repo(t, dep_repo, "gitdep", "0.3.2")
	make_bin_package(t, app_dir, "app")

	old_dir, wd_err := os.getwd(context.allocator)
	if !testing.expectf(t, wd_err == nil, "getwd failed: %v", wd_err) {
		return
	}
	defer os.setwd(old_dir)
	set_err := os.setwd(app_dir)
	if !testing.expectf(t, set_err == nil, "setwd failed: %v", set_err) {
		return
	}

	_, err := command_add([]string{"renamed", "--git", dep_repo, "--version", "^0.3.0"})
	if !testing.expectf(t, err == nil, "command_add failed: %s", error_to_string(err)) {
		return
	}

	manifest, manifest_err := load_manifest(app_dir)
	if !testing.expectf(t, manifest_err == "", "load manifest failed: %s", manifest_err) {
		return
	}
	testing.expect_value(t, len(manifest.dependencies), 1)
	testing.expect_value(t, manifest.dependencies[0].alias, "renamed")
	testing.expect_value(t, manifest.dependencies[0].package_name, "gitdep")

	lock, lock_err := load_lockfile(app_dir)
	if !testing.expectf(t, lock_err == "", "load lockfile failed: %s", lock_err) {
		return
	}
	testing.expect_value(t, len(lock.packages), 1)
	testing.expect_value(t, lock.packages[0].git, dep_repo)
	testing.expect_value(t, lock.packages[0].version, "0.3.2")
	testing.expect(t, lock.packages[0].rev != "")
}

@(test)
command_add_git_modpkg_dependency_writes_lockfile :: proc(t: ^testing.T) {
	root := make_test_dir(t, "git-modpkg-add")
	defer os.remove_all(root)

	dep_repo := join_path({root, "odin-http"})
	app_dir := join_path({root, "app"})
	make_modpkg_git_repo(t, dep_repo, "odin-http", "0.0.4-beta", "http")
	make_bin_package(t, app_dir, "app")

	old_dir, wd_err := os.getwd(context.allocator)
	if !testing.expectf(t, wd_err == nil, "getwd failed: %v", wd_err) {
		return
	}
	defer os.setwd(old_dir)
	set_err := os.setwd(app_dir)
	if !testing.expectf(t, set_err == nil, "setwd failed: %v", set_err) {
		return
	}

	_, err := command_add([]string{"http", "--git", dep_repo, "--version", "^0.0.4"})
	if !testing.expectf(t, err == nil, "command_add failed: %s", error_to_string(err)) {
		return
	}

	manifest, manifest_err := load_manifest(app_dir)
	if !testing.expectf(t, manifest_err == "", "load manifest failed: %s", manifest_err) {
		return
	}
	testing.expect_value(t, len(manifest.dependencies), 1)
	testing.expect_value(t, manifest.dependencies[0].alias, "http")
	testing.expect_value(t, manifest.dependencies[0].package_name, "odin-http")

	lock, lock_err := load_lockfile(app_dir)
	if !testing.expectf(t, lock_err == "", "load lockfile failed: %s", lock_err) {
		return
	}
	testing.expect_value(t, len(lock.packages), 1)
	testing.expect_value(t, lock.packages[0].git, dep_repo)
	testing.expect_value(t, lock.packages[0].version, "0.0.4-beta")
	testing.expect_value(t, lock.packages[0].lib_path, ".")
}

@(test)
build_adapter_with_path_dependency :: proc(t: ^testing.T) {
	root := make_test_dir(t, "build")
	defer os.remove_all(root)

	dep_dir := join_path({root, "dep"})
	app_dir := join_path({root, "app"})
	make_lib_package(t, dep_dir, "dep", "0.1.0")
	make_bin_package(t, app_dir, "app")

	app_main := `package main

import "dep:dep"

main :: proc() {
	_ = dep.value
}
`
	write_text(t, join_path({app_dir, "src", "main.odin"}), app_main)

	old_dir, wd_err := os.getwd(context.allocator)
	if !testing.expectf(t, wd_err == nil, "getwd failed: %v", wd_err) {
		return
	}
	defer os.setwd(old_dir)
	set_err := os.setwd(app_dir)
	if !testing.expectf(t, set_err == nil, "setwd failed: %v", set_err) {
		return
	}

	_, err := command_add([]string{dep_dir})
	if !testing.expectf(t, err == nil, "command_add path failed: %s", error_to_string(err)) {
		return
	}
	_, check_err := run_odin_command(.Check, nil)
	testing.expectf(t, check_err == nil, "odin check failed: %s", error_to_string(check_err))
}

@(test)
build_adapter_with_modpkg_path_dependency :: proc(t: ^testing.T) {
	root := make_test_dir(t, "build-modpkg")
	defer os.remove_all(root)

	dep_dir := join_path({root, "odin-http"})
	app_dir := join_path({root, "app"})
	make_modpkg_package(t, dep_dir, "odin-http", "0.0.4-beta", "http")
	make_bin_package(t, app_dir, "app")

	app_main := `package main

import http "http:odin-http"

main :: proc() {
	_ = http.value
}
`
	write_text(t, join_path({app_dir, "src", "main.odin"}), app_main)

	old_dir, wd_err := os.getwd(context.allocator)
	if !testing.expectf(t, wd_err == nil, "getwd failed: %v", wd_err) {
		return
	}
	defer os.setwd(old_dir)
	set_err := os.setwd(app_dir)
	if !testing.expectf(t, set_err == nil, "setwd failed: %v", set_err) {
		return
	}

	_, err := command_add([]string{"http", "--path", dep_dir})
	if !testing.expectf(t, err == nil, "command_add path failed: %s", error_to_string(err)) {
		return
	}
	_, check_err := run_odin_command(.Check, nil)
	testing.expectf(t, check_err == nil, "odin check failed: %s", error_to_string(check_err))
}
