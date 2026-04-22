package main

import "core:fmt"
import "core:path/filepath"
import "core:strings"

find_inline_field :: proc(fields: [dynamic]Inline_Field, key: string) -> string {
	for field in fields {
		if field.key == key {
			return field.value
		}
	}
	return ""
}

parse_dependency_value :: proc(alias, value: string) -> (DependencySpec, string) {
	spec := DependencySpec{alias = alias}
	trimmed := strings.trim_space(value)
	if (len(trimmed) > 0 && trimmed[0] == '{') || strings.contains(trimmed, "{") {
		fields, ok := parse_inline_fields(value)
		if !ok {
			return spec, errorf("invalid dependency table for %q", alias)
		}
		spec.package_name, _ = parse_toml_string(find_inline_field(fields, "package"))
		spec.git, _ = parse_toml_string(find_inline_field(fields, "git"))
		spec.path, _ = parse_toml_string(find_inline_field(fields, "path"))
		spec.version, _ = parse_toml_string(find_inline_field(fields, "version"))
		spec.tag, _ = parse_toml_string(find_inline_field(fields, "tag"))
		spec.branch, _ = parse_toml_string(find_inline_field(fields, "branch"))
		spec.rev, _ = parse_toml_string(find_inline_field(fields, "rev"))
	} else {
		version, ok := parse_toml_string(value)
		if !ok {
			return spec, errorf("invalid dependency value for %q", alias)
		}
		spec.version = version
	}
	return spec, ""
}

manifest_default_bin :: proc(manifest: ^PackageManifest) {
	if manifest.has_package && len(manifest.bins) == 0 && manifest.lib_path == "" {
		append(&manifest.bins, BinaryTarget{name = manifest.name, path = "src"})
	}
}

parse_manifest_text :: proc(text, root_dir, path: string) -> (PackageManifest, string) {
	manifest := PackageManifest{
		root_dir = root_dir,
		manifest_path = path,
	}

	section := ""
	current_bin := -1
	text_copy := text
	line_no := 0
	for raw_line in strings.split_lines_iterator(&text_copy) {
		line_no += 1
		line := trim_comment(raw_line)
		if line == "" {
			continue
		}
		if strings.has_prefix(line, "[[") {
			if !strings.has_suffix(line, "]]") {
				return manifest, errorf("%s:%d: invalid array table", path, line_no)
			}
			name := strings.trim_space(line[2:len(line)-2])
			if name == "bin" {
				append(&manifest.bins, BinaryTarget{})
				current_bin = len(manifest.bins) - 1
				section = "bin"
				continue
			}
			return manifest, errorf("%s:%d: unsupported array table %q", path, line_no, name)
		}
		if strings.has_prefix(line, "[") {
			if !strings.has_suffix(line, "]") {
				return manifest, errorf("%s:%d: invalid table header", path, line_no)
			}
			section = strings.trim_space(line[1:len(line)-1])
			current_bin = -1
			switch section {
			case "package", "workspace", "lib", "dependencies":
			case:
				return manifest, errorf("%s:%d: unsupported table %q", path, line_no, section)
			}
			continue
		}

		key, value, ok := split_key_value(line)
		if !ok {
			return manifest, errorf("%s:%d: expected key/value pair", path, line_no)
		}

		switch section {
		case "package":
			manifest.has_package = true
			switch key {
			case "name":
				manifest.name, ok = parse_toml_string(value)
				if !ok {
					return manifest, errorf("%s:%d: invalid package name", path, line_no)
				}
			case "version":
				manifest.version, ok = parse_toml_string(value)
				if !ok {
					return manifest, errorf("%s:%d: invalid package version", path, line_no)
				}
			case:
			}
		case "workspace":
			manifest.has_workspace = true
			switch key {
			case "members":
				manifest.workspace_members, ok = parse_string_array(value)
				if !ok {
					return manifest, errorf("%s:%d: invalid workspace members array", path, line_no)
				}
			case "default-member":
				manifest.workspace_default, ok = parse_toml_string(value)
				if !ok {
					return manifest, errorf("%s:%d: invalid default-member", path, line_no)
				}
			case:
			}
		case "lib":
			if key == "path" {
				manifest.lib_path, ok = parse_toml_string(value)
				if !ok {
					return manifest, errorf("%s:%d: invalid lib path", path, line_no)
				}
			}
		case "dependencies":
			spec, dep_err := parse_dependency_value(key, value)
			if dep_err != "" {
				return manifest, errorf("%s:%d: %s", path, line_no, dep_err)
			}
			append(&manifest.dependencies, spec)
		case "bin":
			if current_bin < 0 {
				return manifest, errorf("%s:%d: no active [[bin]] table", path, line_no)
			}
			switch key {
			case "name":
				manifest.bins[current_bin].name, ok = parse_toml_string(value)
				if !ok {
					return manifest, errorf("%s:%d: invalid bin name", path, line_no)
				}
			case "path":
				manifest.bins[current_bin].path, ok = parse_toml_string(value)
				if !ok {
					return manifest, errorf("%s:%d: invalid bin path", path, line_no)
				}
			case:
			}
		case:
			return manifest, errorf("%s:%d: key/value pair outside supported table", path, line_no)
		}
	}

	if manifest.has_package && manifest.name == "" {
		return manifest, errorf("%s: package.name is required", path)
	}
	if manifest.has_workspace && len(manifest.workspace_members) == 0 {
		// Empty workspaces are allowed but usually accidental.
	}
	manifest_default_bin(&manifest)
	return manifest, ""
}

load_manifest :: proc(dir: string) -> (PackageManifest, string) {
	manifest_path := manifest_path_for(dir)
	content, err := read_file_string(manifest_path)
	if err != "" {
		return {}, err
	}
	return parse_manifest_text(content, dir, manifest_path)
}

dependency_to_inline_toml :: proc(dep: DependencySpec) -> string {
	fields := make([dynamic]string, 0, 0, context.allocator)
	if dep.package_name != "" && dep.package_name != dep.alias {
		append(&fields, fmt.tprintf("package = %s", quote_toml_string(dep.package_name)))
	}
	if dep.git != "" {
		append(&fields, fmt.tprintf("git = %s", quote_toml_string(dep.git)))
	}
	if dep.path != "" {
		append(&fields, fmt.tprintf("path = %s", quote_toml_string(dep.path)))
	}
	if dep.version != "" {
		append(&fields, fmt.tprintf("version = %s", quote_toml_string(dep.version)))
	}
	if dep.tag != "" {
		append(&fields, fmt.tprintf("tag = %s", quote_toml_string(dep.tag)))
	}
	if dep.branch != "" {
		append(&fields, fmt.tprintf("branch = %s", quote_toml_string(dep.branch)))
	}
	if dep.rev != "" {
		append(&fields, fmt.tprintf("rev = %s", quote_toml_string(dep.rev)))
	}
	return fmt.tprintf("%s%s%s", "{ ", join_strings(fields, ", "), " }")
}

manifest_to_text :: proc(manifest: PackageManifest) -> string {
	builder := strings.builder_make(context.allocator)
	defer strings.builder_destroy(&builder)

	if manifest.has_package {
		strings.write_string(&builder, "[package]\n")
		strings.write_string(&builder, fmt.tprintf("name = %s\n", quote_toml_string(manifest.name)))
		strings.write_string(&builder, fmt.tprintf("version = %s\n", quote_toml_string(manifest.version)))
		strings.write_string(&builder, "\n")
	}

	if manifest.has_workspace {
		strings.write_string(&builder, "[workspace]\n")
		member_items := make([dynamic]string, 0, 0, context.allocator)
		for member in manifest.workspace_members {
			append(&member_items, quote_toml_string(member))
		}
		strings.write_string(&builder, fmt.tprintf("members = [%s]\n", join_strings(member_items, ", ")))
		if manifest.workspace_default != "" {
			strings.write_string(&builder, fmt.tprintf("default-member = %s\n", quote_toml_string(manifest.workspace_default)))
		}
		strings.write_string(&builder, "\n")
	}

	if manifest.lib_path != "" {
		strings.write_string(&builder, "[lib]\n")
		strings.write_string(&builder, fmt.tprintf("path = %s\n\n", quote_toml_string(manifest.lib_path)))
	}

	for bin in manifest.bins {
		strings.write_string(&builder, "[[bin]]\n")
		strings.write_string(&builder, fmt.tprintf("name = %s\n", quote_toml_string(bin.name)))
		strings.write_string(&builder, fmt.tprintf("path = %s\n\n", quote_toml_string(bin.path)))
	}

	strings.write_string(&builder, "[dependencies]\n")
	for dep in manifest.dependencies {
		strings.write_string(&builder, fmt.tprintf("%s = %s\n", dep.alias, dependency_to_inline_toml(dep)))
	}

	return strings.clone(strings.to_string(builder), context.allocator)
}

save_manifest :: proc(manifest: PackageManifest) -> string {
	return write_file_string(manifest.manifest_path, manifest_to_text(manifest))
}

parse_lockfile_text :: proc(text, path: string) -> (LockFile, string) {
	lock := LockFile{version = 1}
	current := -1

	text_copy := text
	line_no := 0
	for raw_line in strings.split_lines_iterator(&text_copy) {
		line_no += 1
		line := trim_comment(raw_line)
		if line == "" {
			continue
		}
		if line == "[[package]]" {
			append(&lock.packages, LockPackage{})
			current = len(lock.packages) - 1
			continue
		}

		key, value, ok := split_key_value(line)
		if !ok {
			return lock, errorf("%s:%d: expected key/value pair", path, line_no)
		}

		if current < 0 {
			if key == "version" {
				lock.version, ok = parse_int_value(value)
				if !ok {
					return lock, errorf("%s:%d: invalid lockfile version", path, line_no)
				}
				continue
			}
			return lock, errorf("%s:%d: unsupported top-level lockfile entry", path, line_no)
		}

		entry := &lock.packages[current]
		switch key {
		case "name":
			entry.name, ok = parse_toml_string(value)
		case "source":
			entry.source, ok = parse_toml_string(value)
		case "git":
			entry.git, ok = parse_toml_string(value)
		case "path":
			entry.path, ok = parse_toml_string(value)
		case "requested":
			entry.requested, ok = parse_toml_string(value)
		case "version":
			entry.version, ok = parse_toml_string(value)
		case "rev":
			entry.rev, ok = parse_toml_string(value)
		case "lib-path":
			entry.lib_path, ok = parse_toml_string(value)
		case "dependencies":
			entry.dependencies, ok = parse_string_array(value)
		case:
			ok = true
		}
		if !ok {
			return lock, errorf("%s:%d: invalid value for %q", path, line_no, key)
		}
	}

	return lock, ""
}

load_lockfile :: proc(root_dir: string) -> (LockFile, string) {
	path := lockfile_path_for(root_dir)
	if !path_exists(path) {
		return LockFile{version = 1}, ""
	}
	content, err := read_file_string(path)
	if err != "" {
		return {}, err
	}
	return parse_lockfile_text(content, path)
}

lockfile_to_text :: proc(lock: LockFile) -> string {
	builder := strings.builder_make(context.allocator)
	defer strings.builder_destroy(&builder)

	strings.write_string(&builder, fmt.tprintf("version = %d\n\n", lock.version))
	for pkg in lock.packages {
		strings.write_string(&builder, "[[package]]\n")
		strings.write_string(&builder, fmt.tprintf("name = %s\n", quote_toml_string(pkg.name)))
		strings.write_string(&builder, fmt.tprintf("source = %s\n", quote_toml_string(pkg.source)))
		if pkg.git != "" {
			strings.write_string(&builder, fmt.tprintf("git = %s\n", quote_toml_string(pkg.git)))
		}
		if pkg.path != "" {
			strings.write_string(&builder, fmt.tprintf("path = %s\n", quote_toml_string(pkg.path)))
		}
		if pkg.requested != "" {
			strings.write_string(&builder, fmt.tprintf("requested = %s\n", quote_toml_string(pkg.requested)))
		}
		if pkg.version != "" {
			strings.write_string(&builder, fmt.tprintf("version = %s\n", quote_toml_string(pkg.version)))
		}
		if pkg.rev != "" {
			strings.write_string(&builder, fmt.tprintf("rev = %s\n", quote_toml_string(pkg.rev)))
		}
		if pkg.lib_path != "" {
			strings.write_string(&builder, fmt.tprintf("lib-path = %s\n", quote_toml_string(pkg.lib_path)))
		}
		deps := make([dynamic]string, 0, 0, context.allocator)
		for dep in pkg.dependencies {
			append(&deps, quote_toml_string(dep))
		}
		strings.write_string(&builder, fmt.tprintf("dependencies = [%s]\n\n", join_strings(deps, ", ")))
	}

	return strings.clone(strings.to_string(builder), context.allocator)
}

save_lockfile :: proc(root_dir: string, lock: LockFile) -> string {
	return write_file_string(lockfile_path_for(root_dir), lockfile_to_text(lock))
}

relative_manifest_path :: proc(base_dir, abs_path: string) -> string {
	rel, rel_err := filepath.rel(base_dir, abs_path, context.allocator)
	if rel_err != .None {
		return abs_path
	}
	return rel
}
