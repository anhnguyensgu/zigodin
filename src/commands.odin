package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

render_help :: proc() -> string {
	return `cagodin commands:
  cagodin new <name> [--lib]
  cagodin init [path] [--lib]
  cagodin add <source|alias> [--git URL] [--path DIR] [--version VER] [--tag TAG] [--branch BRANCH] [--rev REV] [--rename NAME]
  cagodin remove <alias>
  cagodin update [names...]
  cagodin tree [-p package]
  cagodin build [-p package] [-- <odin args...>]
  cagodin run [-p package] [-- <odin args...>]
  cagodin test [-p package] [-- <odin args...>]
  cagodin check [-p package] [-- <odin args...>]
`
}

command_help :: proc(args: []string) -> (CommandResult, Error) {
	_ = args
	_, write_err := os.write_string(os.stdout, render_help())
	if write_err != nil {
		return 0, new_errorf(.Io, "ERR_HELP_WRITE", "failed to write help: %v", write_err)
	}
	return 0, nil
}

parse_package_select_options :: proc(args: []string) -> (PackageSelectOptions, string) {
	opts := PackageSelectOptions{}
	i := 0
	for i < len(args) {
		arg := args[i]
		if arg == "--" {
			for extra in args[i+1:] {
				append(&opts.passthrough, extra)
			}
			break
		}
		if arg == "-p" || arg == "--package" {
			if i+1 >= len(args) {
				return opts, "missing value for -p/--package"
			}
			opts.package_name = args[i+1]
			i += 2
			continue
		}
		append(&opts.passthrough, arg)
		i += 1
	}
	return opts, ""
}

parse_add_options :: proc(args: []string) -> (AddOptions, string) {
	opts := AddOptions{}
	positionals := make([dynamic]string, 0, 0, context.allocator)

	i := 0
	for i < len(args) {
		arg := args[i]
		if strings.has_prefix(arg, "--") {
			if i+1 >= len(args) {
				return opts, errorf("missing value for %s", arg)
			}
			value := args[i+1]
			switch arg {
			case "--git":
				opts.git = value
			case "--path":
				opts.path = value
			case "--version":
				opts.version = value
			case "--tag":
				opts.tag = value
			case "--branch":
				opts.branch = value
			case "--rev":
				opts.rev = value
			case "--rename":
				opts.rename = value
			case:
				return opts, errorf("unknown flag %s", arg)
			}
			i += 2
			continue
		}
		append(&positionals, arg)
		i += 1
	}

	if len(positionals) == 0 && opts.git == "" && opts.path == "" {
		return opts, "add requires a dependency source or alias"
	}
	if len(positionals) > 0 {
		opts.source_or_name = positionals[0]
	}
	return opts, ""
}

parse_bool_flag :: proc(args: []string, name: string) -> (bool, [dynamic]string) {
	result := false
	rest := make([dynamic]string, 0, 0, context.allocator)
	for arg in args {
		if arg == name {
			result = true
		} else {
			append(&rest, arg)
		}
	}
	return result, rest
}

scaffold_manifest :: proc(root_dir, name: string, as_lib: bool) -> PackageManifest {
	manifest := PackageManifest{
		root_dir = root_dir,
		manifest_path = manifest_path_for(root_dir),
		has_package = true,
		name = name,
		version = "0.1.0",
	}
	if as_lib {
		manifest.lib_path = join_path({"src", sanitize_identifier(name)})
	} else {
		append(&manifest.bins, BinaryTarget{name = name, path = "src"})
	}
	return manifest
}

scaffold_package_files :: proc(root_dir, name: string, as_lib: bool) -> string {
	if err := ensure_dir(root_dir); err != "" {
		return err
	}
	if as_lib {
		lib_dir := join_path({root_dir, "src", sanitize_identifier(name)})
		if err := ensure_dir(lib_dir); err != "" {
			return err
		}
		content := fmt.tprintf(`package %s

version :: "%s"
`, sanitize_identifier(name), "0.1.0")
		return write_file_string(join_path({lib_dir, "lib.odin"}), content)
	}

	src_dir := join_path({root_dir, "src"})
	if err := ensure_dir(src_dir); err != "" {
		return err
	}
	content := `package main

import "core:fmt"

main :: proc() {
	fmt.println("hello from cagodin")
}
`
	return write_file_string(join_path({src_dir, "main.odin"}), content)
}

create_package :: proc(root_dir, name: string, as_lib: bool) -> string {
	if path_exists(manifest_path_for(root_dir)) {
		return errorf("%s already exists", manifest_path_for(root_dir))
	}
	manifest := scaffold_manifest(root_dir, name, as_lib)
	if err := scaffold_package_files(root_dir, name, as_lib); err != "" {
		return err
	}
	return save_manifest(manifest)
}

current_dir_or_path :: proc(args: []string) -> (string, [dynamic]string, string) {
	if len(args) == 0 {
		cwd, err := os.getwd(context.allocator)
		if err != nil {
			return "", {}, errorf("failed to determine working directory: %v", err)
		}
		return cwd, {}, ""
	}
	rest := make([dynamic]string, 0, 0, context.allocator)
	for arg in args[1:] {
		append(&rest, arg)
	}
	return args[0], rest, ""
}

command_new :: proc(args: []string) -> (CommandResult, Error) {
	as_lib, rest := parse_bool_flag(args, "--lib")
	if len(rest) == 0 {
		return 0, new_error(.Validation, "ERR_NEW_USAGE", "new requires a package name")
	}
	name := rest[0]
	target_dir := join_path({".", name})
	normalized_dir, err := normalize_user_path(".", target_dir)
	if err != "" {
		return 0, error_from_string(err, "ERR_NEW_PATH", .Validation)
	}
	if create_err := create_package(normalized_dir, name, as_lib); create_err != "" {
		return 0, error_from_string(create_err, "ERR_NEW_CREATE", .Io)
	}
	return 0, nil
}

command_init :: proc(args: []string) -> (CommandResult, Error) {
	as_lib, rest := parse_bool_flag(args, "--lib")
	target_dir, _, err := current_dir_or_path(rest[:])
	if err != "" {
		return 0, error_from_string(err, "ERR_INIT_PATH", .Validation)
	}
	target_dir, err = normalize_user_path(".", target_dir)
	if err != "" {
		return 0, error_from_string(err, "ERR_INIT_PATH", .Validation)
	}
	name := filepath.base(target_dir)
	if create_err := create_package(target_dir, name, as_lib); create_err != "" {
		return 0, error_from_string(create_err, "ERR_INIT_CREATE", .Io)
	}
	return 0, nil
}

find_dependency_index :: proc(manifest: PackageManifest, alias: string) -> int {
	for dep, i in manifest.dependencies {
		if dep.alias == alias {
			return i
		}
	}
	return -1
}

inspect_add_source :: proc(owner: PackageManifest, opts: AddOptions) -> (DependencySpec, string) {
	spec := DependencySpec{
		alias = opts.rename,
		git = opts.git,
		path = opts.path,
		version = opts.version,
		tag = opts.tag,
		branch = opts.branch,
		rev = opts.rev,
	}

	if spec.git == "" && spec.path == "" {
		if looks_like_url(opts.source_or_name) {
			spec.git = opts.source_or_name
		} else {
			spec.path = opts.source_or_name
		}
	} else if spec.alias == "" && opts.source_or_name != "" {
		spec.alias = opts.source_or_name
	}

	pkg: ResolvedPackage
	err: string
	if spec.path != "" {
		pkg, err = resolve_path_source(&spec, owner.root_dir)
	} else if spec.git != "" {
		pkg, err = resolve_git_source(&spec, LockFile{version = 1}, true)
	} else {
		return spec, "dependency source must be a path or git URL"
	}
	if err != "" {
		return spec, err
	}

	if spec.alias == "" {
		spec.alias = pkg.name
	}
	if spec.alias != pkg.name {
		spec.package_name = pkg.name
	}
	if spec.path != "" {
		rel, rel_err := filepath.rel(owner.root_dir, pkg.root_dir, context.allocator)
		if rel_err == .None {
			spec.path = rel
		} else {
			spec.path = pkg.root_dir
		}
	}
	return spec, ""
}

command_add :: proc(args: []string) -> (CommandResult, Error) {
	opts, err := parse_add_options(args)
	if err != "" {
		return 0, error_from_string(err, "ERR_ADD_OPTIONS", .Validation)
	}
	workspace, workspace_err := find_workspace_context(".")
	if workspace_err != "" {
		return 0, error_from_string(workspace_err, "ERR_ADD_WORKSPACE", .Workspace)
	}
	if !workspace.current_package.has_package {
		return 0, new_error(.Validation, "ERR_ADD_CONTEXT", "add must be run from a package directory")
	}
	manifest := workspace.current_package
	spec, spec_err := inspect_add_source(manifest, opts)
	if spec_err != "" {
		return 0, error_from_string(spec_err, "ERR_ADD_SPEC", .Validation)
	}
	index := find_dependency_index(manifest, spec.alias)
	if index >= 0 {
		manifest.dependencies[index] = spec
	} else {
		append(&manifest.dependencies, spec)
	}
	if save_err := save_manifest(manifest); save_err != "" {
		return 0, error_from_string(save_err, "ERR_ADD_SAVE", .Io)
	}
	lock, lock_err := load_lockfile(workspace.root_dir)
	if lock_err != "" {
		return 0, error_from_string(lock_err, "ERR_ADD_LOAD_LOCK", .Io)
	}
	graph, graph_err := resolve_graph(manifest, workspace, lock, true)
	if graph_err != "" {
		return 0, error_from_string(graph_err, "ERR_ADD_RESOLVE", .Dependency)
	}
	if save_lock_err := save_lockfile(workspace.root_dir, graph.lockfile); save_lock_err != "" {
		return 0, error_from_string(save_lock_err, "ERR_ADD_SAVE_LOCK", .Io)
	}
	return 0, nil
}

command_remove :: proc(args: []string) -> (CommandResult, Error) {
	if len(args) == 0 {
		return 0, new_error(.Validation, "ERR_REMOVE_USAGE", "remove requires a dependency alias")
	}
	workspace, workspace_err := find_workspace_context(".")
	if workspace_err != "" {
		return 0, error_from_string(workspace_err, "ERR_REMOVE_WORKSPACE", .Workspace)
	}
	manifest := workspace.current_package
	index := find_dependency_index(manifest, args[0])
	if index < 0 {
		return 0, new_errorf(.Validation, "ERR_REMOVE_NOT_FOUND", "dependency %q was not found", args[0])
	}
	ordered_remove(&manifest.dependencies, index)
	if err := save_manifest(manifest); err != "" {
		return 0, error_from_string(err, "ERR_REMOVE_SAVE", .Io)
	}
	lock, lock_err := load_lockfile(workspace.root_dir)
	if lock_err != "" {
		return 0, error_from_string(lock_err, "ERR_REMOVE_LOAD_LOCK", .Io)
	}
	graph, graph_err := resolve_graph(manifest, workspace, lock, true)
	if graph_err != "" {
		return 0, error_from_string(graph_err, "ERR_REMOVE_RESOLVE", .Dependency)
	}
	if save_lock_err := save_lockfile(workspace.root_dir, graph.lockfile); save_lock_err != "" {
		return 0, error_from_string(save_lock_err, "ERR_REMOVE_SAVE_LOCK", .Io)
	}
	return 0, nil
}

resolve_selected_graph :: proc(opts: PackageSelectOptions, update_mode: bool) -> (WorkspaceContext, PackageManifest, ResolvedGraph, string) {
	workspace, workspace_err := find_workspace_context(".")
	if workspace_err != "" {
		return {}, {}, {}, workspace_err
	}
	selected, selected_err := select_package(workspace, opts)
	if selected_err != "" {
		return workspace, {}, {}, selected_err
	}
	lock, lock_err := load_lockfile(workspace.root_dir)
	if lock_err != "" {
		return workspace, selected, {}, lock_err
	}
	graph, graph_err := resolve_graph(selected, workspace, lock, update_mode)
	if graph_err != "" {
		return workspace, selected, graph, graph_err
	}
	if save_err := save_lockfile(workspace.root_dir, graph.lockfile); save_err != "" {
		return workspace, selected, graph, save_err
	}
	return workspace, selected, graph, ""
}

command_update :: proc(args: []string) -> (CommandResult, Error) {
	opts, err := parse_package_select_options(args)
	if err != "" {
		return 0, error_from_string(err, "ERR_UPDATE_OPTIONS", .Validation)
	}
	_, _, _, resolve_err := resolve_selected_graph(opts, true)
	if resolve_err != "" {
		return 0, error_from_string(resolve_err, "ERR_UPDATE_RESOLVE", .Dependency)
	}
	return 0, nil
}

print_tree_package :: proc(graph: ResolvedGraph, manifest: PackageManifest, indent: string, seen: ^[dynamic]string) {
	for dep in manifest.dependencies {
		target_name := dep.package_name
		if target_name == "" {
			target_name = dep.alias
		}
		fmt.printfln("%s%s -> %s", indent, dep.alias, target_name)
		already_seen := false
		for name in seen^ {
			if name == target_name {
				already_seen = true
				break
			}
		}
		if already_seen {
			continue
		}
		append(seen, target_name)
		for pkg in graph.packages {
			if pkg.name == target_name {
				print_tree_package(graph, pkg.manifest, fmt.tprintf("%s  ", indent), seen)
				break
			}
		}
	}
}

command_tree :: proc(args: []string) -> (CommandResult, Error) {
	opts, err := parse_package_select_options(args)
	if err != "" {
		return 0, error_from_string(err, "ERR_TREE_OPTIONS", .Validation)
	}
	_, selected, graph, graph_err := resolve_selected_graph(opts, false)
	if graph_err != "" {
		return 0, error_from_string(graph_err, "ERR_TREE_RESOLVE", .Dependency)
	}
	fmt.printfln("%s", selected.name)
	seen := make([dynamic]string, 0, 0, context.allocator)
	append(&seen, selected.name)
	print_tree_package(graph, selected, "  ", &seen)
	return 0, nil
}

select_build_target :: proc(manifest: PackageManifest) -> (string, bool, string) {
	if len(manifest.bins) > 0 {
		return join_path({manifest.root_dir, manifest.bins[0].path}), false, ""
	}
	if manifest.lib_path != "" {
		return join_path({manifest.root_dir, manifest.lib_path}), true, ""
	}
	return "", false, errorf("package %q does not define a build target", manifest.name)
}

run_odin_command :: proc(kind: CommandKind, args: []string) -> (CommandResult, Error) {
	opts, err := parse_package_select_options(args)
	if err != "" {
		return 0, error_from_string(err, "ERR_ODIN_OPTIONS", .Validation)
	}
	_, selected, graph, graph_err := resolve_selected_graph(opts, false)
	if graph_err != "" {
		return 0, error_from_string(graph_err, "ERR_ODIN_RESOLVE", .Dependency)
	}
	target_path, is_lib, target_err := select_build_target(selected)
	if target_err != "" {
		return 0, error_from_string(target_err, "ERR_ODIN_TARGET", .Validation)
	}

	if kind == .Run && is_lib {
		return 0, new_errorf(.Validation, "ERR_ODIN_RUN_LIBRARY", "package %q is library-only and cannot be run", selected.name)
	}

	cmd := make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "odin")
	#partial switch kind {
	case .Build:
		append(&cmd, "build")
	case .Run:
		append(&cmd, "run")
	case .Test:
		append(&cmd, "test")
	case .Check:
		append(&cmd, "check")
	}
	append(&cmd, target_path)
	if kind == .Build && is_lib {
		append(&cmd, "-build-mode:static")
	}
	for alias in graph.aliases {
		append(&cmd, fmt.tprintf("-collection:%s=%s", alias.alias, alias.collection_path))
	}
	for extra in opts.passthrough {
		append(&cmd, extra)
	}
	result, run_err := run_command(cmd, "")
	if run_err != "" {
		return 0, error_from_string(run_err, "ERR_ODIN_RUN_COMMAND", .Command)
	}
	if result.stdout != "" {
		fmt.print("%s", result.stdout)
	}
	if result.stderr != "" {
		fmt.eprint("%s", result.stderr)
	}
	if result.exit_code != 0 {
		return result.exit_code, new_errorf_command(.Command, "ERR_ODIN_EXIT_CODE", join_strings(cmd, " "), result.exit_code, "odin exited with status %d", result.exit_code)
	}
	return 0, nil
}
