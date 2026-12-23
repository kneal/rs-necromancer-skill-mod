// Editor helpers for the mod's game data assets. Sets a follower's monster by path. The class lives only in the game, so it can't be loaded here; a soft path is
// all the asset stores. Called from unreal/Scripts/make_followers.py.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"
#include "FollowerDataAsset.h"
#include "Engine/Blueprint.h"
#include "NecromancyCookLibrary.generated.h"

UCLASS()
class NECROMANCYCOOK_API UNecromancyCookLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static void SetFollowerClassPath(UFollowerDataAsset* Asset, const FString& ClassPath)
	{
		if (Asset) { Asset->FollowerClass = TSoftClassPtr<AActor>(FSoftObjectPath(ClassPath)); Asset->MarkPackageDirty(); }
	}

	// The friendly-fire guard (2026-12-23): a DamageModifier Blueprint whose ModifyDamage returns 0 when the attacker
	// (DamageInfo.Instigator) is a DominionAICharacter whose own AiDamageComponent lists this same modifier, and the
	// amount unchanged otherwise. Only our minions carry it, so only their hits on each other are stopped. Built here
	// because Python can't add graph nodes. Compiles it; OutLog has every step and the compiler's messages.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static UBlueprint* BuildNoFriendlyFireModifier(const FString& PackagePath, FString& OutLog);

	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static FString GetFollowerClassPath(const UFollowerDataAsset* Asset)
	{
		return Asset ? Asset->FollowerClass.ToSoftObjectPath().ToString() : FString();
	}
};
