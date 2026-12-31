// Editor helpers for the mod's game data assets. Sets a follower's monster by path. The class lives only in the game, so it can't be loaded here; a soft path is
// all the asset stores. Called from unreal/Scripts/make_followers.py.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"
#include "FollowerDataAsset.h"
#include "BuildingPieceData.h"
#include "WearableStubs.h"
#include "Engine/Blueprint.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInterface.h"
#include "Components/BoxComponent.h"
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

	// A cape's mesh data (P29 step 3): the game's cape model and our material, by path (the model can't be loaded here).
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static void SetWearableMeshData(UWearableEquipmentMeshData* Asset, const FString& MeshPath, const FString& MaterialPath)
	{
		if (!Asset) return;
		Asset->SoftSkeletalMesh = TSoftObjectPtr<UObject>(FSoftObjectPath(MeshPath));
		Asset->Materials = { TSoftObjectPtr<UObject>(FSoftObjectPath(MaterialPath)) };
		Asset->MarkPackageDirty();
	}

	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static FString DescribeWearableMeshData(const UWearableEquipmentMeshData* Asset)
	{
		if (!Asset) return TEXT("none");
		FString Mats;
		for (const TSoftObjectPtr<UObject>& M : Asset->Materials) Mats += M.ToSoftObjectPath().ToString() + TEXT(" ");
		return FString::Printf(TEXT("mesh=%s materials=%s"), *Asset->SoftSkeletalMesh.ToSoftObjectPath().ToString(), *Mats);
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

	// --- The Ossuary Altar's own actor (P28, 2026-12-29): see OssuaryAltarBuilder.cpp and make_ossuary_altar.py.

	// A new Blueprint of Parent at PackagePath (the package must not exist yet).
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static UBlueprint* MakeBlueprint(UClass* Parent, const FString& PackagePath, FString& OutLog);

	// A component of this Blueprint's own, with a fixed id when Guid is given (the stand-in parent must use the game's
	// ids: a child's override of it is found by owner class and id). NativeParent: a native part to attach to, or none.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static UActorComponent* AddComponent(UBlueprint* BP, UClass* ComponentClass, FName VariableName, const FString& Guid,
		FName NativeParent, FString& OutLog);

	// A static mesh part (see AddComponent). Collision off unless bCollision. bAbsoluteRotation as on the game's
	// candle flames.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool AddMeshPart(UBlueprint* BP, FName VariableName, FName NativeParent, UStaticMesh* Mesh, const FTransform& Transform,
		const TArray<UMaterialInterface*>& Materials, bool bCollision, bool bAbsoluteRotation, FString& OutLog);

	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool AddPointLightPart(UBlueprint* BP, FName VariableName, FName NativeParent, const FVector& Location,
		const FLinearColor& Color, float Intensity, float Radius, FString& OutLog);

	// The crafting station row on a crafting component: the Blueprint's own (stand-in), or an override of an
	// inherited one (bOverrideInherited), which makes this Blueprint's own copy of the parent's component.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool SetCraftingRow(UBlueprint* BP, FName ComponentVariable, bool bOverrideInherited, UDataTable* Table, FName Row,
		FString& OutLog);

	// This Blueprint's own copy of a component an ancestor Blueprint added (its InheritableComponentHandler override,
	// keyed by the owner class and the SCS node's id). Made on the first call; later calls return the same template.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static UActorComponent* OverrideInherited(UBlueprint* BP, FName Variable, FString& OutLog);

	// Renames this Blueprint's own SCS component's template object (stand-ins only): the game's template may keep an
	// older name than <Variable>_GEN_VARIABLE, and a child's override imports the template by name.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool RenameTemplate(UBlueprint* BP, FName Variable, const FString& TemplateName, FString& OutLog);

	// Hides a part for good: not visible, hidden in game, no collision or overlaps, not started on spawn.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool HidePart(UActorComponent* Part, FString& OutLog);

	// A box's extent and place: a template of its own or an override (see OverrideInherited).
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool SetBox(UBoxComponent* Box, const FVector& Extent, const FVector& Location, const FVector& Scale, FString& OutLog);

	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool CompileBlueprint(UBlueprint* BP, FString& OutLog);

	// A native part's place and visibility on the default object (after the last compile).
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool SetDefaultPlacement(UBlueprint* BP, FName Part, const FVector& Location, bool bVisible, FString& OutLog);

	// A native part's collision on the default object: 0 none, 1 query only, 3 query and physics (ECollisionEnabled).
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool SetDefaultCollision(UBlueprint* BP, FName Part, int32 CollisionEnabled, FString& OutLog);

	// Values on the default object's native parts (after the last compile). Mesh: the Mesh part's mesh.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool SetDefaultMesh(UBlueprint* BP, FName Part, UStaticMesh* Mesh, FString& OutLog);

	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static bool SetDefaultBox(UBlueprint* BP, FName Part, const FVector& Extent, const FVector& Location, const FVector& Scale,
		FString& OutLog);

	// Components, their ids and parents, overrides and the native parts' values, for the log.
	UFUNCTION(BlueprintCallable, Category = "Necromancy")
	static FString DescribeBlueprint(UBlueprint* BP);

	/** The cooked (game) property order of a class or struct, one name per line: the order unversioned data indexes. */
	UFUNCTION(BlueprintCallable, Category = "Necromancy|Cook")
	static FString DescribeCookedLayout(UStruct* Struct);

	/** Writes every loaded class's and struct's cooked property order to a file, for comparing with the game's usmap. */
	UFUNCTION(BlueprintCallable, Category = "Necromancy|Cook")
	static int32 WriteAllCookedLayouts(const FString& Path);
};
