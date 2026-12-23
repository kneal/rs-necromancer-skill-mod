// Sets a follower's monster by path. The class lives only in the game, so it can't be loaded here; a soft path is
// all the asset stores. Called from unreal/Scripts/make_followers.py.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"
#include "FollowerDataAsset.h"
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

	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static FString GetFollowerClassPath(const UFollowerDataAsset* Asset)
	{
		return Asset ? Asset->FollowerClass.ToSoftObjectPath().ToString() : FString();
	}
};
