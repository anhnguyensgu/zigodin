package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"

MANIFEST_FILENAME :: "Cagodin.toml"
LOCK_FILENAME     :: "Cagodin.lock"
CACHE_APP_DIR     :: "cagodin"

errorf :: proc(format: string, args: ..any) -> string {
	return fmt.tprintf(format, ..args)
}

fatal :: proc(message: string) -> ! {
	fmt.eprintfln("%s", message)
	os.exit(1)
}

path_exists :: proc(path: string) -> bool {
	temp_allocator := context.temp_allocator
	info, err := os.stat(path, temp_allocator)
	if err != nil {
		return false
	}
	os.file_info_delete(info, temp_allocator)
	return true
}

is_directory :: proc(path: string) -> bool {
	temp_allocator := context.temp_allocator
	info, err := os.stat(path, temp_allocator)
	if err != nil {
		return false
	}
	defer os.file_info_delete(info, temp_allocator)
	return info.type == .Directory
}

must_abs_path :: proc(path: string) -> (string, string) {
	abs, err := filepath.abs(path, context.allocator)
	if err != nil {
		return "", errorf("failed to make absolute path for %q: %v", path, err)
	}
	return abs, ""
}

must_clean_path :: proc(path: string) -> (string, string) {
	clean, err := filepath.clean(path, context.allocator)
	if err != nil {
		return "", errorf("failed to clean path %q: %v", path, err)
	}
	return clean, ""
}

normalize_user_path :: proc(base_dir, input_path: string) -> (string, string) {
	base := base_dir
	if !filepath.is_abs(base) {
		cwd, cwd_err := os.getwd(context.allocator)
		if cwd_err != nil {
			return "", errorf("failed to determine working directory: %v", cwd_err)
		}
		base = join_path({cwd, base})
	}

	path := input_path
	if !filepath.is_abs(path) {
		joined, join_err := filepath.join({base, path}, context.allocator)
		if join_err != nil {
			return "", errorf("failed to join path %q: %v", input_path, join_err)
		}
		path = joined
	}

	clean, err := filepath.clean(path, context.allocator)
	if err != nil {
		return "", errorf("failed to normalize path %q: %v", input_path, err)
	}
	return clean, ""
}

join_path :: proc(parts: []string) -> string {
	joined, err := filepath.join(parts, context.allocator)
	if err != nil {
		fatal(errorf("failed to join path: %v", err))
	}
	return joined
}

manifest_path_for :: proc(dir: string) -> string {
	return join_path({dir, MANIFEST_FILENAME})
}

lockfile_path_for :: proc(dir: string) -> string {
	return join_path({dir, LOCK_FILENAME})
}

ensure_dir :: proc(path: string) -> string {
	if path_exists(path) {
		if is_directory(path) {
			return ""
		}
		return errorf("%q already exists and is not a directory", path)
	}
	if err := os.mkdir_all(path); err != nil {
		return errorf("failed to create directory %q: %v", path, err)
	}
	return ""
}

read_file_string :: proc(path: string) -> (string, string) {
	data, err := os.read_entire_file(path, context.allocator)
	if err != nil {
		return "", errorf("failed to read %q: %v", path, err)
	}
	return string(data), ""
}

write_file_string :: proc(path, content: string) -> string {
	if err := os.write_entire_file(path, content); err != nil {
		return errorf("failed to write %q: %v", path, err)
	}
	return ""
}

trim_comment :: proc(line: string) -> string {
	in_string := false
	escaped := false
	for ch, i in line {
		if escaped {
			escaped = false
			continue
		}
		if ch == '\\' && in_string {
			escaped = true
			continue
		}
		if ch == '"' {
			in_string = !in_string
			continue
		}
		if ch == '#' && !in_string {
			return strings.trim_space(line[:i])
		}
	}
	return strings.trim_space(line)
}

split_key_value :: proc(line: string) -> (string, string, bool) {
	in_string := false
	braces := 0
	brackets := 0
	escaped := false
	for ch, i in line {
		if escaped {
			escaped = false
			continue
		}
		if ch == '\\' && in_string {
			escaped = true
			continue
		}
		if ch == '"' {
			in_string = !in_string
			continue
		}
		if !in_string {
			switch ch {
			case '{':
				braces += 1
			case '}':
				braces -= 1
			case '[':
				brackets += 1
			case ']':
				brackets -= 1
			case '=':
				if braces == 0 && brackets == 0 {
					key := strings.trim_space(line[:i])
					value := strings.trim_space(line[i+1:])
					return key, value, true
				}
			}
		}
	}
	return "", "", false
}

parse_toml_string :: proc(value: string) -> (string, bool) {
	if len(value) < 2 || value[0] != '"' || value[len(value)-1] != '"' {
		return "", false
	}
	builder := strings.builder_make(context.allocator)
	defer strings.builder_destroy(&builder)

	i := 1
	for i < len(value)-1 {
		ch := value[i]
		if ch == '\\' {
			i += 1
			if i >= len(value)-1 {
				return "", false
			}
			esc := value[i]
			switch esc {
			case 'n':
				strings.write_byte(&builder, '\n')
			case 'r':
				strings.write_byte(&builder, '\r')
			case 't':
				strings.write_byte(&builder, '\t')
			case '"':
				strings.write_byte(&builder, '"')
			case '\\':
				strings.write_byte(&builder, '\\')
			case:
				return "", false
			}
			i += 1
			continue
		}
		strings.write_byte(&builder, ch)
		i += 1
	}
	return strings.clone(strings.to_string(builder), context.allocator), true
}

quote_toml_string :: proc(value: string) -> string {
	builder := strings.builder_make(context.allocator)
	defer strings.builder_destroy(&builder)

	strings.write_byte(&builder, '"')
	for ch in value {
		switch ch {
		case '\\':
			strings.write_string(&builder, "\\\\")
		case '"':
			strings.write_string(&builder, "\\\"")
		case '\n':
			strings.write_string(&builder, "\\n")
		case '\r':
			strings.write_string(&builder, "\\r")
		case '\t':
			strings.write_string(&builder, "\\t")
		case:
			strings.write_byte(&builder, byte(ch))
		}
	}
	strings.write_byte(&builder, '"')
	return strings.clone(strings.to_string(builder), context.allocator)
}

parse_string_array :: proc(value: string) -> ([dynamic]string, bool) {
	result := make([dynamic]string, 0, 0, context.allocator)
	trimmed := strings.trim_space(value)
	if len(trimmed) < 2 || trimmed[0] != '[' || trimmed[len(trimmed)-1] != ']' {
		return result, false
	}
	content := strings.trim_space(trimmed[1:len(trimmed)-1])
	if content == "" {
		return result, true
	}

	start := 0
	in_string := false
	escaped := false
	for i := 0; i <= len(content); i += 1 {
		at_end := i == len(content)
		if !at_end {
			ch := content[i]
			if escaped {
				escaped = false
				continue
			}
			if ch == '\\' && in_string {
				escaped = true
				continue
			}
			if ch == '"' {
				in_string = !in_string
				continue
			}
		}
		if at_end || (!in_string && content[i] == ',') {
			part := strings.trim_space(content[start:i])
			item, ok := parse_toml_string(part)
			if !ok {
				return result, false
			}
			append(&result, item)
			start = i + 1
		}
	}
	return result, true
}

Inline_Field :: struct {
	key:   string,
	value: string,
}

parse_inline_fields :: proc(value: string) -> ([dynamic]Inline_Field, bool) {
	result := make([dynamic]Inline_Field, 0, 0, context.allocator)
	trimmed := strings.trim_space(value)
	if len(trimmed) < 2 || trimmed[0] != '{' || trimmed[len(trimmed)-1] != '}' {
		return result, false
	}
	content := strings.trim_space(trimmed[1:len(trimmed)-1])
	if content == "" {
		return result, true
	}

	start := 0
	in_string := false
	escaped := false
	brackets := 0
	braces := 0
	for i := 0; i <= len(content); i += 1 {
		at_end := i == len(content)
		if !at_end {
			ch := content[i]
			if escaped {
				escaped = false
				continue
			}
			if ch == '\\' && in_string {
				escaped = true
				continue
			}
			if ch == '"' {
				in_string = !in_string
				continue
			}
			if !in_string {
				switch ch {
				case '[':
					brackets += 1
				case ']':
					brackets -= 1
				case '{':
					braces += 1
				case '}':
					braces -= 1
				}
			}
		}

		if at_end || (!in_string && brackets == 0 && braces == 0 && content[i] == ',') {
			part := strings.trim_space(content[start:i])
			key, field_value, ok := split_key_value(part)
			if !ok {
				return result, false
			}
			append(&result, Inline_Field{key = key, value = field_value})
			start = i + 1
		}
	}
	return result, true
}

parse_int_value :: proc(value: string) -> (int, bool) {
	return strconv.parse_int(strings.trim_space(value))
}

looks_like_url :: proc(value: string) -> bool {
	return strings.contains(value, "://") || strings.has_prefix(value, "git@") || strings.has_suffix(value, ".git")
}

looks_like_path :: proc(value: string) -> bool {
	return strings.has_prefix(value, ".") || strings.has_prefix(value, "/") || strings.has_prefix(value, "~") || strings.contains(value, "/") || strings.contains(value, "\\")
}

basename_without_ext :: proc(path: string) -> string {
	base := filepath.base(path)
	stem := filepath.stem(base)
	if stem == "" {
		return base
	}
	return stem
}

sanitize_identifier :: proc(value: string) -> string {
	builder := strings.builder_make(context.allocator)
	defer strings.builder_destroy(&builder)

	for ch, i in value {
		if ('a' <= ch && ch <= 'z') || ('A' <= ch && ch <= 'Z') || ch == '_' || (i > 0 && '0' <= ch && ch <= '9') {
			strings.write_byte(&builder, byte(ch))
		} else {
			strings.write_byte(&builder, '_')
		}
	}
	result := strings.clone(strings.to_string(builder), context.allocator)
	if result == "" {
		return "pkg"
	}
	return result
}

hash_string :: proc(value: string) -> string {
	hash := u64(1469598103934665603)
	for ch in value {
		hash ~= u64(ch)
		hash *= 1099511628211
	}
	buf: [16]byte
	hex := "0123456789abcdef"
	for i in 0..<16 {
		shift := u64((15 - i) * 4)
		buf[i] = hex[(hash >> shift) & 0xF]
	}
	return strings.clone(string(buf[:]), context.allocator)
}

trim_v_prefix :: proc(value: string) -> string {
	if strings.has_prefix(value, "v") {
		return value[1:]
	}
	return value
}

join_strings :: proc(items: [dynamic]string, sep: string) -> string {
	builder := strings.builder_make(context.allocator)
	defer strings.builder_destroy(&builder)
	for item, i in items {
		if i > 0 {
			strings.write_string(&builder, sep)
		}
		strings.write_string(&builder, item)
	}
	return strings.clone(strings.to_string(builder), context.allocator)
}
