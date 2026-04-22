package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"

Exec_Result :: struct {
	exit_code: int,
	stdout:    string,
	stderr:    string,
}

run_command :: proc(command: [dynamic]string, cwd: string) -> (Exec_Result, string) {
	desc := os.Process_Desc{
		command = command[:],
	}
	if cwd != "" {
		desc.working_dir = cwd
	}
	state, stdout, stderr, err := os.process_exec(desc, context.allocator)
	if err != nil {
		return {}, errorf("failed to execute %s: %v", join_strings(command, " "), err)
	}
	return Exec_Result{
		exit_code = state.exit_code,
		stdout = string(stdout),
		stderr = string(stderr),
	}, ""
}

run_command_ok :: proc(command: [dynamic]string, cwd: string) -> (Exec_Result, string) {
	result, err := run_command(command, cwd)
	if err != "" {
		return result, err
	}
	if result.exit_code != 0 {
		message := strings.trim_space(result.stderr)
		if message == "" {
			message = strings.trim_space(result.stdout)
		}
		if message == "" {
			message = fmt.tprintf("command %s failed with exit code %d", join_strings(command, " "), result.exit_code)
		}
		return result, message
	}
	return result, ""
}

cache_root_writable :: proc(root: string) -> bool {
	probe_path := join_path({root, ".cagodin-write-test"})
	write_err := write_file_string(probe_path, "")
	if write_err != "" {
		return false
	}
	_ = os.remove(probe_path)
	return true
}

cache_root_candidates :: proc() -> ([dynamic]string, string) {
	roots := make([dynamic]string, 0, 0, context.allocator)
	override := os.get_env("CAGODIN_CACHE_DIR", context.allocator)
	if override != "" {
		append(&roots, override)
		return roots, ""
	}

	root, user_err := os.user_cache_dir(context.allocator)
	if user_err == nil {
		append(&roots, join_path({root, CACHE_APP_DIR}))
	}

	cwd, cwd_err := os.getwd(context.allocator)
	if cwd_err != nil {
		if len(roots) > 0 {
			return roots, ""
		}
		if user_err != nil {
			return {}, errorf("failed to find cache directory: %v", user_err)
		}
		return {}, errorf("failed to determine fallback cache directory: %v", cwd_err)
	}
	append(&roots, join_path({cwd, ".cagodin", "cache"}))
	return roots, ""
}

writable_cache_root_dir :: proc() -> (string, string) {
	roots, err := cache_root_candidates()
	if err != "" {
		return "", err
	}
	for root in roots {
		if ensure_err := ensure_dir(root); ensure_err == "" && cache_root_writable(root) {
			return root, ""
		}
	}
	return "", "failed to find writable cache directory"
}

git_repo_cache_path :: proc(root, url: string) -> string {
	return join_path({root, "repos", fmt.tprintf("%s.git", hash_string(url))})
}

git_checkout_cache_path :: proc(root, url, rev, source_name: string) -> string {
	return join_path({root, "checkouts", hash_string(url), rev, source_name})
}

find_existing_git_repo_cache_dir :: proc(url: string) -> (string, bool, string) {
	roots, err := cache_root_candidates()
	if err != "" {
		return "", false, err
	}
	for root in roots {
		dir := git_repo_cache_path(root, url)
		if path_exists(dir) {
			return dir, true, ""
		}
	}
	return "", false, ""
}

find_existing_git_checkout_cache_dir :: proc(url, rev, source_name: string) -> (string, bool, string) {
	roots, err := cache_root_candidates()
	if err != "" {
		return "", false, err
	}
	for root in roots {
		dir := git_checkout_cache_path(root, url, rev, source_name)
		if path_exists(dir) {
			return dir, true, ""
		}
	}
	return "", false, ""
}

git_repo_cache_dir :: proc(url: string) -> (string, string) {
	root, err := writable_cache_root_dir()
	if err != "" {
		return "", err
	}
	dir := git_repo_cache_path(root, url)
	return dir, ensure_dir(filepath.dir(dir, context.allocator))
}

git_checkout_cache_dir :: proc(url, rev, source_name: string) -> (string, string) {
	root, err := writable_cache_root_dir()
	if err != "" {
		return "", err
	}
	dir := git_checkout_cache_path(root, url, rev, source_name)
	return dir, ensure_dir(filepath.dir(dir, context.allocator))
}

ensure_git_repo :: proc(url: string, refresh: bool) -> (string, string) {
	if !refresh {
		if repo_dir, ok, existing_err := find_existing_git_repo_cache_dir(url); existing_err != "" {
			return "", existing_err
		} else if ok {
			return repo_dir, ""
		}
	}

	repo_dir, err := git_repo_cache_dir(url)
	if err != "" {
		return "", err
	}
	if !path_exists(repo_dir) {
		cmd := make([dynamic]string, 0, 0, context.allocator)
		append(&cmd, "git", "clone", "--mirror", url, repo_dir)
		_, cmd_err := run_command_ok(cmd, "")
		if cmd_err != "" {
			return "", cmd_err
		}
		return repo_dir, ""
	}
	if refresh {
		cmd := make([dynamic]string, 0, 0, context.allocator)
		append(&cmd, "git", "--git-dir", repo_dir, "fetch", "--force", "--tags", "origin")
		_, cmd_err := run_command_ok(cmd, "")
		if cmd_err != "" {
			return "", cmd_err
		}
	}
	return repo_dir, ""
}

git_rev_parse :: proc(repo_dir, ref: string) -> (string, string) {
	cmd := make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "--git-dir", repo_dir, "rev-parse", fmt.tprintf("%s%s", ref, "^{commit}"))
	result, err := run_command_ok(cmd, "")
	if err != "" {
		return "", err
	}
	return strings.trim_space(result.stdout), ""
}

git_list_tags :: proc(repo_dir: string) -> ([dynamic]string, string) {
	cmd := make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "--git-dir", repo_dir, "tag", "--list")
	result, err := run_command_ok(cmd, "")
	if err != "" {
		return {}, err
	}
	tags := make([dynamic]string, 0, 0, context.allocator)
	output := result.stdout
	for line in strings.split_lines_iterator(&output) {
			tag := strings.trim_space(line)
		if tag != "" {
			append(&tags, tag)
		}
	}
	return tags, ""
}

last_separator_index :: proc(value: string) -> int {
	result := -1
	for ch, i in value {
		if ch == '/' || ch == '\\' || ch == ':' {
			result = i
		}
	}
	return result
}

trim_git_suffix :: proc(value: string) -> string {
	if strings.has_suffix(value, ".git") {
		return value[:len(value)-4]
	}
	return value
}

infer_source_name :: proc(value: string) -> string {
	trimmed := strings.trim_space(value)
	if trimmed == "" {
		return "source"
	}
	start := last_separator_index(trimmed)
	name := trimmed
	if start >= 0 && start+1 < len(trimmed) {
		name = trimmed[start+1:]
	}
	name = trim_git_suffix(name)
	if name == "" {
		return "source"
	}
	return name
}

modpkg_path_for :: proc(dir: string) -> string {
	return join_path({dir, "mod.pkg"})
}

find_string_literal_after :: proc(content, key: string) -> (string, bool) {
	key_idx := strings.index(content, key)
	if key_idx < 0 {
		return "", false
	}
	search := content[key_idx+len(key):]
	colon_idx := strings.index(search, ":")
	if colon_idx < 0 {
		return "", false
	}
	search = search[colon_idx+1:]
	quote_idx := strings.index(search, "\"")
	if quote_idx < 0 {
		return "", false
	}
	start := quote_idx
	escaped := false
	for i := start + 1; i < len(search); i += 1 {
		ch := search[i]
		if escaped {
			escaped = false
			continue
		}
		if ch == '\\' {
			escaped = true
			continue
		}
		if ch == '"' {
			value, ok := parse_toml_string(search[start : i+1])
			return value, ok
		}
	}
	return "", false
}

load_modpkg_version :: proc(dir: string) -> (string, string) {
	content, err := read_file_string(modpkg_path_for(dir))
	if err != "" {
		return "", err
	}
	version, ok := find_string_literal_after(content, `"version"`)
	if !ok {
		return "", ""
	}
	return version, ""
}

load_dependency_package :: proc(dir: string, dep: DependencySpec, source_name: string) -> (PackageManifest, string) {
	manifest, manifest_err := load_manifest(dir)
	if manifest_err == "" {
		return manifest, ""
	}

	if !path_exists(modpkg_path_for(dir)) {
		return manifest, manifest_err
	}

	version, version_err := load_modpkg_version(dir)
	if version_err != "" {
		return manifest, version_err
	}

	name := dep.package_name
	if name == "" {
		name = source_name
	}
	return PackageManifest{
		root_dir = dir,
		manifest_path = manifest_path_for(dir),
		name = name,
		version = version,
		lib_path = ".",
	}, ""
}

ensure_git_checkout :: proc(repo_dir, url, rev, source_name: string) -> (string, string) {
	if checkout_dir, ok, existing_err := find_existing_git_checkout_cache_dir(url, rev, source_name); existing_err != "" {
		return "", existing_err
	} else if ok {
		return checkout_dir, ""
	}

	checkout_dir, err := git_checkout_cache_dir(url, rev, source_name)
	if err != "" {
		return "", err
	}
	if path_exists(checkout_dir) {
		return checkout_dir, ""
	}
	cmd := make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "clone", repo_dir, checkout_dir)
	_, clone_err := run_command_ok(cmd, "")
	if clone_err != "" {
		return "", clone_err
	}
	cmd = make([dynamic]string, 0, 0, context.allocator)
	append(&cmd, "git", "-C", checkout_dir, "checkout", "--detach", rev)
	_, checkout_err := run_command_ok(cmd, "")
	if checkout_err != "" {
		_ = os.remove_all(checkout_dir)
		return "", checkout_err
	}
	return checkout_dir, ""
}

parse_semver :: proc(value: string) -> (Semver, bool) {
	trimmed := trim_v_prefix(strings.trim_space(value))
	parts := strings.split(trimmed, ".", context.allocator)
	if len(parts) != 3 {
		return {}, false
	}
	parse_component :: proc(part: string) -> (int, bool) {
		end := 0
		for ch in part {
			if ch < '0' || ch > '9' {
				break
			}
			end += 1
		}
		if end == 0 {
			return 0, false
		}
		return strconv.parse_int(part[:end])
	}

	major, ok := parse_component(parts[0])
	if !ok {
		return {}, false
	}
	minor: int
	minor, ok = parse_component(parts[1])
	if !ok {
		return {}, false
	}
	patch: int
	patch, ok = parse_component(parts[2])
	if !ok {
		return {}, false
	}
	return Semver{
		major = major,
		minor = minor,
		patch = patch,
		raw = trimmed,
	}, true
}

compare_semver :: proc(a, b: Semver) -> int {
	if a.major != b.major {
		if a.major < b.major {
			return -1
		}
		return 1
	}
	if a.minor != b.minor {
		if a.minor < b.minor {
			return -1
		}
		return 1
	}
	if a.patch != b.patch {
		if a.patch < b.patch {
			return -1
		}
		return 1
	}
	return 0
}

semver_matches_constraint :: proc(version: Semver, constraint: string) -> bool {
	trimmed := strings.trim_space(constraint)
	if trimmed == "" || trimmed == "*" {
		return true
	}
	if strings.has_prefix(trimmed, "^") {
		base, ok := parse_semver(trimmed[1:])
		if !ok {
			return false
		}
		if compare_semver(version, base) < 0 {
			return false
		}
		if base.major > 0 {
			return version.major == base.major
		}
		if base.minor > 0 {
			return version.major == 0 && version.minor == base.minor
		}
		return version.major == 0 && version.minor == 0 && version.patch == base.patch
	}
	if strings.has_prefix(trimmed, "=") {
		trimmed = trimmed[1:]
	}
	target, ok := parse_semver(trimmed)
	if !ok {
		return false
	}
	return compare_semver(version, target) == 0
}

best_matching_tag :: proc(repo_dir, constraint: string) -> (string, string) {
	tags, err := git_list_tags(repo_dir)
	if err != "" {
		return "", err
	}
	best_tag := ""
	best_version := Semver{}
	found := false
	for tag in tags {
		version, ok := parse_semver(tag)
		if !ok {
			continue
		}
		if !semver_matches_constraint(version, constraint) {
			continue
		}
		if !found || compare_semver(version, best_version) > 0 {
			best_tag = tag
			best_version = version
			found = true
		}
	}
	if !found {
		return "", errorf("no tag matched version constraint %q", constraint)
	}
	return best_tag, ""
}

lock_entry_for_git :: proc(lock: LockFile, url: string) -> (LockPackage, bool) {
	for pkg in lock.packages {
		if pkg.git == url {
			return pkg, true
		}
	}
	return {}, false
}

lock_entry_for_path :: proc(lock: LockFile, path: string) -> (LockPackage, bool) {
	for pkg in lock.packages {
		if pkg.path == path {
			return pkg, true
		}
	}
	return {}, false
}

lib_collection_path :: proc(pkg: ResolvedPackage) -> string {
	lib_abs := join_path({pkg.root_dir, pkg.lib_path})
	return filepath.dir(lib_abs, context.allocator)
}

requested_string :: proc(dep: ^DependencySpec) -> string {
	if dep.rev != "" {
		return dep.rev
	}
	if dep.tag != "" {
		return dep.tag
	}
	if dep.branch != "" {
		return dep.branch
	}
	if dep.version != "" {
		return dep.version
	}
	return "HEAD"
}

resolve_git_source :: proc(dep: ^DependencySpec, lock: LockFile, update_mode: bool) -> (ResolvedPackage, string) {
	source_name := infer_source_name(dep.git)
	pkg := ResolvedPackage{
		source_kind = .Git,
		git = dep.git,
		requested = requested_string(dep),
	}

	if !update_mode {
		if entry, ok := lock_entry_for_git(lock, dep.git); ok && entry.rev != "" {
			repo_dir, repo_err := ensure_git_repo(dep.git, false)
			if repo_err != "" {
				return pkg, repo_err
			}
				checkout_dir, checkout_err := ensure_git_checkout(repo_dir, dep.git, entry.rev, source_name)
				if checkout_err != "" {
					return pkg, checkout_err
				}
				manifest, manifest_err := load_dependency_package(checkout_dir, dep^, source_name)
			if manifest_err != "" {
				return pkg, manifest_err
			}
			pkg.manifest = manifest
			pkg.name = manifest.name
			pkg.version = entry.version
			pkg.root_dir = checkout_dir
			pkg.lib_path = manifest.lib_path
			pkg.rev = entry.rev
			pkg.source_id = fmt.tprintf("git:%s@%s", dep.git, entry.rev)
			return pkg, ""
		}
	}

	repo_dir, repo_err := ensure_git_repo(dep.git, true)
	if repo_err != "" {
		return pkg, repo_err
	}

	ref := "HEAD"
	version := ""
	if dep.rev != "" {
		ref = dep.rev
	} else if dep.tag != "" {
		ref = dep.tag
		version = trim_v_prefix(dep.tag)
	} else if dep.branch != "" {
		ref = fmt.tprintf("origin/%s", dep.branch)
	} else if dep.version != "" {
		best_tag, best_err := best_matching_tag(repo_dir, dep.version)
		if best_err != "" {
			return pkg, best_err
		}
		ref = best_tag
		version = trim_v_prefix(best_tag)
	}

	rev, rev_err := git_rev_parse(repo_dir, ref)
	if rev_err != "" {
		return pkg, rev_err
	}
	checkout_dir, checkout_err := ensure_git_checkout(repo_dir, dep.git, rev, source_name)
	if checkout_err != "" {
		return pkg, checkout_err
	}
	manifest, manifest_err := load_dependency_package(checkout_dir, dep^, source_name)
	if manifest_err != "" {
		return pkg, manifest_err
	}

	pkg.manifest = manifest
	pkg.name = manifest.name
	pkg.version = manifest.version
	if version != "" {
		pkg.version = version
	}
	pkg.root_dir = checkout_dir
	pkg.lib_path = manifest.lib_path
	pkg.rev = rev
	pkg.source_id = fmt.tprintf("git:%s@%s", dep.git, rev)
	return pkg, ""
}

resolve_path_source :: proc(dep: ^DependencySpec, owner_dir: string) -> (ResolvedPackage, string) {
	source_name := infer_source_name(dep.path)
	pkg := ResolvedPackage{
		source_kind = .Path,
		requested = requested_string(dep),
	}
	path, err := normalize_user_path(owner_dir, dep.path)
	if err != "" {
		return pkg, err
	}
	manifest, manifest_err := load_dependency_package(path, dep^, source_name)
	if manifest_err != "" {
		return pkg, manifest_err
	}
	pkg.manifest = manifest
	pkg.name = manifest.name
	pkg.version = manifest.version
	pkg.root_dir = path
	pkg.lib_path = manifest.lib_path
	pkg.path = path
	pkg.source_id = fmt.tprintf("path:%s", path)
	return pkg, ""
}

resolve_workspace_source :: proc(manifest: PackageManifest) -> ResolvedPackage {
	return ResolvedPackage{
		manifest = manifest,
		name = manifest.name,
		version = manifest.version,
		root_dir = manifest.root_dir,
		lib_path = manifest.lib_path,
		source_kind = .Workspace,
		source_id = fmt.tprintf("workspace:%s", manifest.root_dir),
		requested = "workspace",
	}
}

resolve_dependency_source :: proc(dep: ^DependencySpec, owner: PackageManifest, workspace: WorkspaceContext, lock: LockFile, update_mode: bool) -> (ResolvedPackage, string) {
	requested_name := dep.package_name
	if requested_name == "" {
		requested_name = dep.alias
	}
	if requested_name != "" {
		if manifest, ok := find_local_package_by_name(workspace, requested_name); ok {
			pkg := resolve_workspace_source(manifest)
			return pkg, ""
		}
	}

	if dep.path != "" {
		return resolve_path_source(dep, owner.root_dir)
	}
	if dep.git != "" {
		return resolve_git_source(dep, lock, update_mode)
	}
	return ResolvedPackage{}, errorf("dependency %q must define git or path source", dep.alias)
}

find_resolved_package :: proc(graph: ^ResolvedGraph, package_name: string) -> int {
	for pkg, i in graph.packages {
		if pkg.name == package_name {
			return i
		}
	}
	return -1
}

register_alias_binding :: proc(graph: ^ResolvedGraph, alias: string, pkg: ResolvedPackage) -> string {
	collection_path := lib_collection_path(pkg)
	for binding in graph.aliases {
		if binding.alias == alias {
			if binding.collection_path != collection_path {
				return errorf("alias %q resolves to multiple packages (%s and %s)", alias, binding.source_id, pkg.source_id)
			}
			return ""
		}
	}
	append(&graph.aliases, AliasBinding{
		alias = alias,
		package_name = pkg.name,
		collection_path = collection_path,
		source_id = pkg.source_id,
	})
	return ""
}

lock_entry_from_resolved :: proc(pkg: ResolvedPackage) -> LockPackage {
	entry := LockPackage{
		name = pkg.name,
		source = "workspace",
		requested = pkg.requested,
		version = pkg.version,
		rev = pkg.rev,
		lib_path = pkg.lib_path,
	}
	switch pkg.source_kind {
	case .Workspace:
		entry.source = "workspace"
		entry.path = pkg.root_dir
	case .Path:
		entry.source = "path"
		entry.path = pkg.path
	case .Git:
		entry.source = "git"
		entry.git = pkg.git
	}
	for dep in pkg.manifest.dependencies {
		target_name := dep.package_name
		if target_name == "" {
			target_name = dep.alias
		}
		append(&entry.dependencies, target_name)
	}
	return entry
}

resolve_package_into_graph :: proc(graph: ^ResolvedGraph, owner: PackageManifest, workspace: WorkspaceContext, lock: LockFile, update_mode: bool) -> string {
	for i := 0; i < len(owner.dependencies); i += 1 {
		dep := &owner.dependencies[i]
		pkg, err := resolve_dependency_source(dep, owner, workspace, lock, update_mode)
		if err != "" {
			return errorf("while resolving %s -> %s: %s", owner.name, dep.alias, err)
		}
		if dep.package_name != "" && dep.package_name != pkg.name {
			return errorf("dependency %q expected package %q, got %q", dep.alias, dep.package_name, pkg.name)
		}
		if pkg.lib_path == "" {
			return errorf("package %q does not declare [lib] and cannot be used as a dependency", pkg.name)
		}

		alias_err := register_alias_binding(graph, dep.alias, pkg)
		if alias_err != "" {
			return alias_err
		}

		index := find_resolved_package(graph, pkg.name)
		if index >= 0 {
			existing := graph.packages[index]
			if existing.source_id != pkg.source_id {
				return errorf("package %q resolved to conflicting sources (%s and %s)", pkg.name, existing.source_id, pkg.source_id)
			}
			continue
		}

		append(&graph.packages, pkg)
		if dep_err := resolve_package_into_graph(graph, pkg.manifest, workspace, lock, update_mode); dep_err != "" {
			return dep_err
		}
	}
	return ""
}

resolve_graph :: proc(root: PackageManifest, workspace: WorkspaceContext, lock: LockFile, update_mode: bool) -> (ResolvedGraph, string) {
	graph := ResolvedGraph{
		root = root,
		lockfile = LockFile{version = 1},
	}
	if err := resolve_package_into_graph(&graph, root, workspace, lock, update_mode); err != "" {
		return graph, err
	}
	for pkg in graph.packages {
		if pkg.source_kind == .Workspace {
			continue
		}
		append(&graph.lockfile.packages, lock_entry_from_resolved(pkg))
	}
	return graph, ""
}
