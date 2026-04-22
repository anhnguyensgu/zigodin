package main

import "core:encoding/json"
import "core:os"
import "core:strings"

Validation_Error :: enum {
	NoError,
	MissingChainID,
	MissingTimestamp,
	MissingGasLimit,
	MissingDifficulty,
	MissingExtraData,
	InvalidHexString,
}

Genesis_Config :: struct {
	chain_id: u64 `json:"chainId"`,
}

Genesis_Alloc_Account :: struct {
	balance: string,
}

Genesis :: struct {
	config:     Genesis_Config `json:"config"`,
	timestamp:  string `json:"timestamp"`,
	gas_limit:  string `json:"gasLimit"`,
	difficulty: string `json:"difficulty"`,
	extra_data: string `json:"extraData"`,
	alloc:      map[string]Genesis_Alloc_Account `json:"alloc"`,
}

Error :: union {
	os.Error,
	json.Unmarshal_Error,
	Validation_Error,
}

is_prefixed_hex :: proc(value: string, allow_empty: bool) -> bool {
	if len(value) < 2 {
		return false
	}
	if !strings.equal_fold(value[:2], "0x") {
		return false
	}
	if len(value) == 2 {
		return allow_empty
	}
	for ch in value[2:] {
		if ('0' <= ch && ch <= '9') || ('a' <= ch && ch <= 'f') || ('A' <= ch && ch <= 'F') {
			continue
		}
		return false
	}
	return true
}

validate :: proc(genesis: ^Genesis) -> Validation_Error {
	if genesis.config.chain_id == 0 {
		return .MissingChainID
	}
	if !is_prefixed_hex(genesis.timestamp, false) {
		return .MissingTimestamp
	}
	if !is_prefixed_hex(genesis.gas_limit, false) {
		return .MissingGasLimit
	}
	if !is_prefixed_hex(genesis.difficulty, false) {
		return .MissingDifficulty
	}
	if !is_prefixed_hex(genesis.extra_data, true) {
		return .MissingExtraData
	}
	for _, account in genesis.alloc {
		if !is_prefixed_hex(account.balance, false) {
			return .InvalidHexString
		}
	}
	return .NoError
}

load :: proc(genesis: ^Genesis, path: string) -> Error {
	data, err := os.read_entire_file(path, context.allocator)
	if err != nil {
		return err
	}
	defer delete(data)

	if err := json.unmarshal(data, genesis); err != nil {
		return err
	}
	if validation := validate(genesis); validation != .NoError {
		return validation
	}
	return nil
}
