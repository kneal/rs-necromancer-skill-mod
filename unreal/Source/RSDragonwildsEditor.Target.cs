// Editor build of the cooking project (not the game). Builds the stub module that lets us author game data assets.
using UnrealBuildTool;

public class RSDragonwildsEditorTarget : TargetRules
{
	public RSDragonwildsEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.AddRange(new string[] { "Dominion", "NecromancyCook" });
	}
}
