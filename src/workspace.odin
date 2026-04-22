package main

import "core:path/filepath"

is_manifest_file :: proc(dir: string) -> bool {
	return path_exists(manifest_path_for(dir))
}

find_workspace_context :: proc(start_dir: string) -> (WorkspaceContext, string) {
	ctx := WorkspaceContext{}
	current, err := must_abs_path(start_dir)
	if err != "" {
		return ctx, err
	}

	candidates := make([dynamic]string, 0, 0, context.allocator)
	for {
		if is_manifest_file(current) {
			append(&candidates, current)
		}
		parent := filepath.dir(current, context.allocator)
		if parent == current {
			break
		}
		current = parent
	}
	if len(candidates) == 0 {
		return ctx, errorf("no %s found in %s or its parents", MANIFEST_FILENAME, start_dir)
	}

	for dir in candidates {
		manifest, manifest_err := load_manifest(dir)
		if manifest_err != "" {
			return ctx, manifest_err
		}
		if manifest.has_workspace {
			ctx.root_dir = dir
			ctx.root_manifest = manifest
			ctx.has_workspace = true
			break
		}
	}
	if !ctx.has_workspace {
		manifest, manifest_err := load_manifest(candidates[0])
		if manifest_err != "" {
			return ctx, manifest_err
		}
		ctx.root_dir = candidates[0]
		ctx.root_manifest = manifest
	}

	for dir in candidates {
		manifest, manifest_err := load_manifest(dir)
		if manifest_err != "" {
			return ctx, manifest_err
		}
		if manifest.has_package {
			ctx.current_package = manifest
			break
		}
	}

	if ctx.has_workspace {
		if ctx.root_manifest.has_package {
			append(&ctx.local_packages, ctx.root_manifest)
		}
		for member in ctx.root_manifest.workspace_members {
			member_dir := join_path({ctx.root_dir, member})
			member_manifest, member_err := load_manifest(member_dir)
			if member_err != "" {
				return ctx, member_err
			}
			if !member_manifest.has_package {
				return ctx, errorf("workspace member %q does not define [package]", member_dir)
			}
			append(&ctx.local_packages, member_manifest)
		}
		if !ctx.current_package.has_package && ctx.root_manifest.has_package {
			ctx.current_package = ctx.root_manifest
		}
	} else if ctx.root_manifest.has_package {
		append(&ctx.local_packages, ctx.root_manifest)
		if !ctx.current_package.has_package {
			ctx.current_package = ctx.root_manifest
		}
	}

	return ctx, ""
}

find_local_package_by_name :: proc(ctx: WorkspaceContext, package_name: string) -> (PackageManifest, bool) {
	for manifest in ctx.local_packages {
		if manifest.name == package_name {
			return manifest, true
		}
	}
	return {}, false
}

select_package :: proc(ctx: WorkspaceContext, opts: PackageSelectOptions) -> (PackageManifest, string) {
	if opts.package_name != "" {
		manifest, ok := find_local_package_by_name(ctx, opts.package_name)
		if !ok {
			return {}, errorf("workspace package %q was not found", opts.package_name)
		}
		return manifest, ""
	}

	if ctx.current_package.has_package {
		return ctx.current_package, ""
	}
	if ctx.root_manifest.has_workspace && ctx.root_manifest.workspace_default != "" {
		manifest, ok := find_local_package_by_name(ctx, ctx.root_manifest.workspace_default)
		if ok {
			return manifest, ""
		}
		return {}, errorf("default workspace member %q was not found", ctx.root_manifest.workspace_default)
	}
	return {}, "multiple workspace members exist; use -p <package>"
}
