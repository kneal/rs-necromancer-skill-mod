// Stub of the game's own "Dominion" module, so the cooking project can author assets of its classes. Never shipped:
// the game has the real module; our cooked assets only name /Script/Dominion classes.
using UnrealBuildTool;

public class Dominion : ModuleRules
{
	public Dominion(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		PublicDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine", "GameplayTags" });
	}
}
