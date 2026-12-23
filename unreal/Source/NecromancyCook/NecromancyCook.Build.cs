// Editor-only helpers for authoring the mod's game data assets. Not part of the stub; never shipped.
using UnrealBuildTool;

public class NecromancyCook : ModuleRules
{
	public NecromancyCook(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		PublicDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine", "Dominion", "GameplayTags", "UnrealEd", "BlueprintGraph", "Kismet" });
	}
}
