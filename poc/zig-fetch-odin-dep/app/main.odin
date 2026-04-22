package main

import "core:fmt"
import "core:log"
import http "deps:odin-http"

ping :: proc(req: ^http.Request, res: ^http.Response) {
	_ = req
	http.respond_plain(res, "pong")
}

main :: proc() {
	context.logger = log.create_console_logger(.Debug)

	s: http.Server

	handler := http.handler(proc(_: ^http.Request, res: ^http.Response) {
		res.status = .OK
		http.respond(res)
	})

	http.server_shutdown_on_interrupt(&s)

	fmt.printf("Server stopped: %s", http.listen_and_serve(&s, handler))
}
