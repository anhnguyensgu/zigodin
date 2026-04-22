package main

import "core:fmt"

ErrorKind :: enum {
	None,
	Validation,
	NotFound,
	Io,
	Parse,
	Workspace,
	Dependency,
	Command,
	Internal,
}

CagodinError :: struct {
	kind:      ErrorKind,
	code:      string,
	message:   string,
	path:      string,
	line:      int,
	command:   string,
	exit_code: int,
	cause:     ^CagodinError,
}

Error :: ^CagodinError

new_error :: proc(kind: ErrorKind, code: string, message: string) -> Error {
	err := new(CagodinError)
	err.kind = kind
	err.code = code
	err.message = message
	return err
}

new_errorf :: proc(kind: ErrorKind, code: string, format: string, args: ..any) -> Error {
	return new_error(kind, code, fmt.tprintf(format, ..args))
}

new_errorf_path :: proc(kind: ErrorKind, code, path: string, format: string, args: ..any) -> Error {
	err := new_errorf(kind, code, format, ..args)
	err.path = path
	return err
}

new_errorf_path_line :: proc(kind: ErrorKind, code, path: string, line: int, format: string, args: ..any) -> Error {
	err := new_errorf_path(kind, code, path, format, ..args)
	err.line = line
	return err
}

new_errorf_command :: proc(kind: ErrorKind, code, command: string, exit_code: int, format: string, args: ..any) -> Error {
	err := new_errorf(kind, code, format, ..args)
	err.command = command
	err.exit_code = exit_code
	return err
}

wrap_error :: proc(cause: Error, kind: ErrorKind, code: string, format: string, args: ..any) -> Error {
	err := new_errorf(kind, code, format, ..args)
	err.cause = cause
	return err
}

error_from_string :: proc(msg: string, code: string = "ERR_LEGACY", kind: ErrorKind = .Internal) -> Error {
	if msg == "" {
		return nil
	}
	return new_error(kind, code, msg)
}

error_is :: proc(err: Error, target: ErrorKind) -> bool {
	for e := err; e != nil; e = e.cause {
		if e.kind == target {
			return true
		}
	}
	return false
}

error_to_string :: proc(err: Error) -> string {
	if err == nil {
		return ""
	}

	parts := make([dynamic]string, 0, 0, context.allocator)
	if err.path != "" {
		append(&parts, fmt.tprintf("path=%q", err.path))
	}
	if err.line != 0 {
		append(&parts, fmt.tprintf("line=%d", err.line))
	}
	if err.command != "" {
		append(&parts, fmt.tprintf("command=%q", err.command))
	}
	if err.exit_code != 0 {
		append(&parts, fmt.tprintf("exit=%d", err.exit_code))
	}

	prefix := fmt.tprintf("[%s] %s", err.code, err.message)
	if len(parts) > 0 {
		prefix = fmt.tprintf("%s (%s)", prefix, join_strings(parts, ", "))
	}

	if err.cause != nil {
		return fmt.tprintf("%s\n  caused by: %s", prefix, error_to_string(err.cause))
	}
	return prefix
}
