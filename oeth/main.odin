package main

import "core:fmt"
import "core:log"

main :: proc() {
	context.logger = log.create_console_logger(.Info)

	log.debug("booting")
	log.info("server started")
	log.warn("using default config")
	log.error("request failed")
	log.infof("user=%s id=%d", "alice", 42)
}
