extends RefCounted
## Only invoked by the bundled-function runner, never by chat input.
const USAGE := "/return <integer|fail|run <query-or-function>>"
const OUTSIDE := "/return só funciona dentro das rotinas internas."
const MIN_VALUE := -2147483648
const MAX_VALUE := 2147483647


static func evaluate(args: PackedStringArray, query: Callable, run_child: Callable) -> Dictionary:
    if args.size() == 2 and args[1] != "fail":
        var literal := args[1]
        var digits := literal.trim_prefix("-").trim_prefix("+")
        if digits.length() > 0 and digits.length() <= 10 and literal.is_valid_int():
            var value := int(literal)
            if value >= MIN_VALUE and value <= MAX_VALUE:
                return {"success": true, "result": value}
    elif args.size() >= 3 and args[1] == "run":
        var nested := args.slice(2)
        var outcome: Variant = null
        if nested[0] == "function":
            if nested.size() == 2 and run_child.is_valid():
                outcome = run_child.call(nested[1])
        elif query.is_valid():
            outcome = query.call(nested)
        if outcome is Dictionary:
            var status: Variant = outcome.get("success")
            var value: Variant = outcome.get("result")
            if ((status is bool and status) or (status is int and status == 1)) and value is int and value >= MIN_VALUE and value <= MAX_VALUE:
                return {"success": true, "result": value}
    # Includes explicit fail, rejected queries and child functions with no result.
    return {"success": false, "result": 0}
