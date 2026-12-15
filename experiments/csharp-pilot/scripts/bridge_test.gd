extends Node

func _ready() -> void:
    var strategy_probe: Node = get_node("StrategyMathProbe")

    var normal_result: int = int(strategy_probe.call("CalculateSupply", 120, 35))
    var exhausted_result: int = int(strategy_probe.call("CalculateSupply", 10, 15))
    var zero_result: int = int(strategy_probe.call("CalculateSupply", 0, 0))

    if normal_result != 85:
        push_error("C# bridge failed: expected 85, got %d" % normal_result)
        get_tree().quit(1)
        return

    if exhausted_result != 0:
        push_error("C# bridge failed: supply must not become negative")
        get_tree().quit(1)
        return

    if zero_result != 0:
        push_error("C# bridge failed: zero input should return zero")
        get_tree().quit(1)
        return

    print("C# bridge passed: GDScript successfully called C# supply calculations.")
    get_tree().quit(0)
