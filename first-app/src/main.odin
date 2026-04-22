package main

import "core:fmt"

main :: proc() {
	fmt.println("hello from cagodin")
	s := new(int)
	push(&s, 1)
	push(&s, 2)
	print_out(&s)
	pop(&s)
	print_out(&s)
}

Stack :: struct($T: typeid) {
	value: [dynamic]T,
}

print_out :: proc(a: ^Stack($T)) {
	for value, i in a.value {
		fmt.println("value ", i, ": ", value)
	}
}

new :: proc($T: typeid) -> Stack(T) {
	return Stack(T){value = make([dynamic]T, 0)}
}

push :: proc(s: ^Stack($T), v: T) {
	append(&s.value, v)
}

pop :: proc(s: ^Stack($T)) {
	if len(s.value) <= 0 {
		return
	}
	resize(&s.value, len(s.value) - 1)
}
