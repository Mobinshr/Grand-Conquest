using Godot;

namespace GrandConquest.CSharpPilot;

public partial class StrategyMathProbe : Node
{
    // A small, deterministic strategy calculation callable from GDScript.
    public int CalculateSupply(int available, int upkeep)
    {
        return System.Math.Max(0, available - upkeep);
    }
}
