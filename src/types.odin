package main

DependencySourceKind :: enum {
	Workspace,
	Path,
	Git,
}

BinaryTarget :: struct {
	name: string,
	path: string,
}

DependencySpec :: struct {
	alias:        string,
	package_name: string,
	git:          string,
	path:         string,
	version:      string,
	tag:          string,
	branch:       string,
	rev:          string,
}

PackageManifest :: struct {
	root_dir:              string,
	manifest_path:         string,
	has_package:           bool,
	has_workspace:         bool,
	name:                  string,
	version:               string,
	workspace_members:     [dynamic]string,
	workspace_default:     string,
	lib_path:              string,
	bins:                  [dynamic]BinaryTarget,
	dependencies:          [dynamic]DependencySpec,
}

LockPackage :: struct {
	name:         string,
	source:       string,
	git:          string,
	path:         string,
	requested:    string,
	version:      string,
	rev:          string,
	lib_path:     string,
	dependencies: [dynamic]string,
}

LockFile :: struct {
	version: int,
	packages: [dynamic]LockPackage,
}

ResolvedPackage :: struct {
	manifest:     PackageManifest,
	name:         string,
	version:      string,
	root_dir:     string,
	lib_path:     string,
	source_kind:  DependencySourceKind,
	source_id:    string,
	git:          string,
	path:         string,
	rev:          string,
	requested:    string,
}

AliasBinding :: struct {
	alias:           string,
	package_name:    string,
	collection_path: string,
	source_id:       string,
}

ResolvedGraph :: struct {
	root:      PackageManifest,
	packages:  [dynamic]ResolvedPackage,
	aliases:   [dynamic]AliasBinding,
	lockfile:  LockFile,
}

WorkspaceContext :: struct {
	root_dir:          string,
	root_manifest:     PackageManifest,
	has_workspace:     bool,
	current_package:   PackageManifest,
	local_packages:    [dynamic]PackageManifest,
}

AddOptions :: struct {
	source_or_name: string,
	git:            string,
	path:           string,
	version:        string,
	tag:            string,
	branch:         string,
	rev:            string,
	rename:         string,
}

PackageSelectOptions :: struct {
	package_name: string,
	passthrough:  [dynamic]string,
}

Semver :: struct {
	major: int,
	minor: int,
	patch: int,
	raw:   string,
}
