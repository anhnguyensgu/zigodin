package main

import "core:fmt"
import "core:os"


dispatch :: proc(command: Command) -> (CommandResult, Error) {
	switch cmd in command {
	case SimpleCommand:
		return cmd.handler(cmd.args)
	case OdinCommand:
		return run_odin_command(cmd.kind, cmd.args)
	case:
		return 1, new_error(.Internal, "ERR_UNKNOWN_COMMAND", "unknown command")
	}
}

parse_command :: proc(args: []string) -> (Command, CommandParseError) {
	if len(args) == 0 {
		return SimpleCommand{handler = command_help, args = args}, CommandParseError{}
	}
	switch args[0] {
	case "help", "-h", "--help":
		return SimpleCommand{handler = command_help, args = args[1:]}, CommandParseError{}
	case "new":
		return SimpleCommand{handler = command_new, args = args[1:]}, CommandParseError{}
	case "init":
		return SimpleCommand{handler = command_init, args = args[1:]}, CommandParseError{}
	case "add":
		return SimpleCommand{handler = command_add, args = args[1:]}, CommandParseError{}
	case "remove":
		return SimpleCommand{handler = command_remove, args = args[1:]}, CommandParseError{}
	case "update":
		return SimpleCommand{handler = command_update, args = args[1:]}, CommandParseError{}
	case "tree":
		return SimpleCommand{handler = command_tree, args = args[1:]}, CommandParseError{}
	case "build":
		return OdinCommand{kind = .Build, args = args[1:]}, CommandParseError{}
	case "run":
		return OdinCommand{kind = .Run, args = args[1:]}, CommandParseError{}
	case "test":
		return OdinCommand{kind = .Test, args = args[1:]}, CommandParseError{}
	case "check":
		return OdinCommand{kind = .Check, args = args[1:]}, CommandParseError{}
	case:
		return SimpleCommand{handler = command_help, args = args[1:]}, CommandParseError{
			kind    = .Unknown_Command,
			message = fmt.tprintf("unknown command: %s", args[0]),
		}
	}
}

main :: proc() {
	command, err := parse_command(os.args[1:])
	if err.kind != .None {
		fatal(fmt.tprintf("%s\n\n%s", err.message, render_help()))
	}
	exit_code, dispatch_err := dispatch(command)
	if dispatch_err != nil {
		fatal(error_to_string(dispatch_err))
	}
	if exit_code != 0 {
		os.exit(exit_code)
	}
}
