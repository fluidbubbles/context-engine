begin_test "plugin.json exists and parses"
assert_file_exists "plugin.json" && assert_json_parses "plugin.json" && pass_test

begin_test "plugin.json has name=context-engine"
name=$(jq -r .name plugin.json 2>/dev/null || echo "")
assert_equal "$name" "context-engine" && pass_test

begin_test "config.default.json exists and parses"
assert_file_exists "config.default.json" && assert_json_parses "config.default.json" && pass_test

begin_test "config.default.json has exactly 5 top-level keys"
key_count=$(jq 'keys | length' config.default.json 2>/dev/null || echo 0)
assert_equal "$key_count" "5" && pass_test

begin_test "README.md exists"
assert_file_exists "README.md" && pass_test
