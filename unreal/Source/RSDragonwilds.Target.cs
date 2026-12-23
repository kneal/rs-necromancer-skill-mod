// Game target, required by UnrealBuildTool for a code project. Never built or shipped: we only cook with the editor.
using UnrealBuildTool;

public class RSDragonwildsTarget : TargetRules
{
	public RSDragonwildsTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Game;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.Add("Dominion");
	}
}
