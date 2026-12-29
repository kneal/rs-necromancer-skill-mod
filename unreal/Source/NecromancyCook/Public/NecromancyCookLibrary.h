// Editor helpers for the mod's game data assets. Sets a follower's monster by path. The class lives only in the game, so it can't be loaded here; a soft path is
// all the asset stores. Called from unreal/Scripts/make_followers.py.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"
#include "FollowerDataAsset.h"
#include "BuildingPieceData.h"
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

	// A building piece's soft links, by path (2026-12-29): the game's actor, placement data and icon can't be loaded here.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static void SetBuildingPiecePaths(UBuildingPieceData* Asset, const FString& ActorPath, const FString& DerivedDataPath,
		const FString& IconPath)
	{
		if (!Asset) return;
		Asset->BuildableActor = TSoftObjectPtr<UObject>(FSoftObjectPath(ActorPath));
		Asset->DerivedData = TSoftObjectPtr<UObject>(FSoftObjectPath(DerivedDataPath));
		Asset->DisplayIcon = TSoftObjectPtr<UObject>(FSoftObjectPath(IconPath));
		Asset->MarkPackageDirty();
	}

	// The stability row, as on the game's own pieces. Table is the editor's stand-in at the game table's path.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static void SetBuildingPieceStability(UBuildingPieceData* Asset, UDataTable* Table, const FName RowName)
	{
		if (!Asset) return;
		Asset->BuildingStabilityProfileRowHandle.DataTable = Table;
		Asset->BuildingStabilityProfileRowHandle.RowName = RowName;
		Asset->MarkPackageDirty();
	}

	// The tag must be in Config/DefaultGameplayTags.ini; returns false if it isn't.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool SetBuildingPieceTag(UBuildingPieceData* Asset, const FName TagName)
	{
		const FGameplayTag Tag = FGameplayTag::RequestGameplayTag(TagName, false);
		if (!Asset || !Tag.IsValid()) return false;
		Asset->PieceTag = Tag;
		Asset->MarkPackageDirty();
		return true;
	}

	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static FString DescribeBuildingPiece(const UBuildingPieceData* Asset)
	{
		if (!Asset) return TEXT("none");
		return FString::Printf(TEXT("id=%s name=%s actor=%s derived=%s icon=%s tag=%s stability=%s:%s category=%d"), *Asset->PersistenceID,
			*Asset->InternalName, *Asset->BuildableActor.ToSoftObjectPath().ToString(),
			*Asset->DerivedData.ToSoftObjectPath().ToString(), *Asset->DisplayIcon.ToSoftObjectPath().ToString(),
			*Asset->PieceTag.ToString(),
			Asset->BuildingStabilityProfileRowHandle.DataTable ? *Asset->BuildingStabilityProfileRowHandle.DataTable->GetPathName() : TEXT("none"),
			*Asset->BuildingStabilityProfileRowHandle.RowName.ToString(), static_cast<int32>(Asset->RepresentationCategory));
	}

	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static FString GetFollowerClassPath(const UFollowerDataAsset* Asset)
	{
		return Asset ? Asset->FollowerClass.ToSoftObjectPath().ToString() : FString();
	}
};
