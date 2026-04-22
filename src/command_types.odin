package main

CommandKind :: enum {
	Help,
	New,
	Init,
	Add,
	Remove,
	Update,
	Tree,
	Build,
	Run,
	Test,
	Check,
}

CommandParseErrorKind :: enum {
	None,
	Unknown_Command,
}

CommandParseError :: struct {
	kind:    CommandParseErrorKind,
	message: string,
}

CommandResult :: int

CommandFn :: proc(args: []string) -> (CommandResult, Error)

SimpleCommand :: struct {
	handler: CommandFn,
	args:    []string,
}

OdinCommand :: struct {
	kind: CommandKind, // .Build, .Run, .Test, .Check
	args: []string,
}

Command :: union {
	SimpleCommand,
	OdinCommand,
}
