package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:testing"

create_temp_genesis_path :: proc(t: ^testing.T) -> (dir: string, path: string, ok: bool) {
	tmp_dir, err := os.make_directory_temp("", "oeth-genesis-*", context.allocator)
	if !testing.expectf(t, err == nil, "failed to create temp dir: %v", err) {
		return "", "", false
	}

	genesis_file := fmt.tprintf("genesis_%p.json", t)
	if !testing.expectf(t, genesis_file != "", "failed to format genesis file name") {
		_ = os.remove(tmp_dir)
		delete(tmp_dir)
		return "", "", false
	}

	genesis_path, join_err := filepath.join({tmp_dir, genesis_file}, context.allocator)
	if !testing.expectf(t, join_err == nil, "failed to build genesis path: %v", join_err) {
		_ = os.remove(tmp_dir)
		delete(tmp_dir)
		return "", "", false
	}

	return tmp_dir, genesis_path, true
}

free_genesis :: proc(genesis: ^Genesis) {
	for address, account in genesis.alloc {
		delete(address)
		delete(account.balance)
	}
	delete(genesis.alloc)
	delete(genesis.timestamp)
	delete(genesis.gas_limit)
	delete(genesis.difficulty)
	delete(genesis.extra_data)
}

assert_validation_error :: proc(t: ^testing.T, err: Error, expected: Validation_Error) {
	if !testing.expectf(t, err != nil, "expected validation error %q, got nil", expected) {
		return
	}

	validation, ok := err.(Validation_Error)
	if !testing.expectf(t, ok, "expected validation error but got non-validation error") {
		return
	}
	testing.expect_value(t, validation, expected)
}

@(test)
load_parses_valid_genesis :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 1337
  },
  "timestamp": "0x5",
  "gasLimit": "0x1c9c380",
  "difficulty": "0x1",
  "extraData": "0x",
  "alloc": {
    "0x0000000000000000000000000000000000000001": {
      "balance": "0xde0b6b3a7640000"
    }
  }
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	if !testing.expectf(t, err == nil, "load should parse valid file: %v", err) {
		return
	}

	testing.expect_value(t, genesis.config.chain_id, 1337)
	testing.expect_value(t, genesis.timestamp, "0x5")
	testing.expect_value(
		t,
		genesis.alloc["0x0000000000000000000000000000000000000001"].balance,
		"0xde0b6b3a7640000",
	)
}

@(test)
load_rejects_invalid_genesis :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	invalid_content := `{ "config": { "chainId": 1337 }, "timestamp": "0x5"` // truncated JSON
	if err := os.write_entire_file(path, invalid_content);
	   !testing.expectf(t, err == nil, "failed writing invalid genesis: %v", err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	testing.expectf(t, err != nil, "load should reject invalid JSON")
}

@(test)
load_rejects_missing_chain_id :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 0
  },
  "timestamp": "0x5",
  "gasLimit": "0x1c9c380",
  "difficulty": "0x1",
  "extraData": "0x",
  "alloc": {}
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	assert_validation_error(t, err, .MissingChainID)
}

@(test)
load_rejects_invalid_balance_hex :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 1337
  },
  "timestamp": "0x5",
  "gasLimit": "0x1c9c380",
  "difficulty": "0x1",
  "extraData": "0x",
  "alloc": {
    "0x0000000000000000000000000000000000000001": {
      "balance": "bad-balance"
    }
  }
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	assert_validation_error(t, err, .InvalidHexString)
}

@(test)
load_rejects_missing_timestamp :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 1337
  },
  "timestamp": "",
  "gasLimit": "0x1c9c380",
  "difficulty": "0x1",
  "extraData": "0x",
  "alloc": {}
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	assert_validation_error(t, err, .MissingTimestamp)
}

@(test)
load_rejects_missing_gas_limit :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 1337
  },
  "timestamp": "0x5",
  "gasLimit": "",
  "difficulty": "0x1",
  "extraData": "0x",
  "alloc": {}
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	assert_validation_error(t, err, .MissingGasLimit)
}

@(test)
load_rejects_missing_difficulty :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 1337
  },
  "timestamp": "0x5",
  "gasLimit": "0x1c9c380",
  "difficulty": "",
  "extraData": "0x",
  "alloc": {}
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	assert_validation_error(t, err, .MissingDifficulty)
}

@(test)
load_rejects_missing_extra_data :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 1337
  },
  "timestamp": "0x5",
  "gasLimit": "0x1c9c380",
  "difficulty": "0x1",
  "alloc": {}
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	assert_validation_error(t, err, .MissingExtraData)
}

@(test)
load_accepts_uppercase_hex_balance :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 1337
  },
  "timestamp": "0x5",
  "gasLimit": "0x1c9c380",
  "difficulty": "0x1",
  "extraData": "0x",
  "alloc": {
    "0x0000000000000000000000000000000000000001": {
      "balance": "0xDE0B6B3A7640000"
    }
  }
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	testing.expectf(t, err == nil, "load should accept mixed-case hex digits: %v", err)
	testing.expect_value(
		t,
		genesis.alloc["0x0000000000000000000000000000000000000001"].balance,
		"0xDE0B6B3A7640000",
	)
}

@(test)
load_accepts_uppercase_hex_prefix :: proc(t: ^testing.T) {
	dir, path, ok := create_temp_genesis_path(t)
	if !ok {
		return
	}
	defer os.remove(dir)
	defer delete(dir)
	defer os.remove(path)
	defer delete(path)

	content := `{
  "config": {
    "chainId": 1337
  },
  "timestamp": "0X5",
  "gasLimit": "0X1c9c380",
  "difficulty": "0X1",
  "extraData": "0X",
  "alloc": {
    "0X0000000000000000000000000000000000000001": {
      "balance": "0xDE0B6B3A7640000"
    }
  }
}`
	write_err := os.write_entire_file(path, content)
	if !testing.expectf(t, write_err == nil, "failed writing genesis fixture: %v", write_err) {
		return
	}

	genesis: Genesis
	err := load(&genesis, path)
	defer free_genesis(&genesis)
	testing.expectf(t, err == nil, "load should accept uppercase hex prefix: %v", err)
	testing.expect_value(
		t,
		genesis.timestamp,
		"0X5",
	)
	testing.expect_value(
		t,
		genesis.alloc["0X0000000000000000000000000000000000000001"].balance,
		"0xDE0B6B3A7640000",
	)
}

@(test)
load_rejects_missing_file :: proc(t: ^testing.T) {
	temp_dir, temp_err := os.temp_dir(context.allocator)
	if !testing.expectf(t, temp_err == nil, "temp dir lookup failed: %v", temp_err) {
		return
	}
	defer delete(temp_dir)
	missing, join_err := filepath.join({temp_dir, "oeth-does-not-exist-genesis-test.json"}, context.allocator)
	if !testing.expectf(t, join_err == nil, "failed to build missing file path: %v", join_err) {
		return
	}
	defer delete(missing)
	genesis: Genesis
	err := load(&genesis, missing)
	defer free_genesis(&genesis)
	testing.expectf(t, err != nil, "load should reject missing file")
}
