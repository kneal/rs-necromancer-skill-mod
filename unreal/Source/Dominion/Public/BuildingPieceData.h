// Stub of the game's /Script/Dominion.BuildingPieceData, so the cooking project can make our own build-menu piece
// (the Ossuary Altar, P27, 2026-12-29). Fields in the usmap's order (CL-271820, BuildingPieceData : DominionDataAsset,
// propcount 24); the cook writes them by position. Values seen in the game's cooked BUILDPIECE_CraftingStation_Rune_Altar.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "GameplayTagContainer.h"
#include "DominionDataAsset.h"
#include "BuildingPieceData.generated.h"

UENUM(BlueprintType)
enum class EBuildingPieceRepresentationCategory : uint8
{
	IndividuallyReplicatedAndPersistedActor, Lightweight, ManagedActor, InstancedMesh
};

// Row type of the game's StabilityProfileDataTable, only so the editor can hold a stand-in of that table (to link to
// it). Its fields are left out: the stand-in is never cooked into our pak, and the game has the real table.
USTRUCT(BlueprintType)
struct FStabilityProfile : public FTableRowBase
{
	GENERATED_BODY()
};

USTRUCT(BlueprintType)
struct FResourceRequirement
{
	GENERATED_BODY()
	UPROPERTY(EditAnywhere, BlueprintReadWrite) int32 Amount = 0;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TObjectPtr<UObject> ItemData;
};

USTRUCT(BlueprintType)
struct FBuildingPieceProxyData
{
	GENERATED_BODY()
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TSoftObjectPtr<UObject> ProxyMesh;
};

UCLASS(BlueprintType)
class DOMINION_API UBuildingPieceData : public UDominionDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TSoftObjectPtr<UObject> DerivedData;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FText DisplayName;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FText Description;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FGameplayTag Category;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TSoftObjectPtr<UObject> DisplayIcon;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TSoftObjectPtr<UObject> BuildableActor;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TArray<FResourceRequirement> Requirements;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TArray<FResourceRequirement> ReducedRefundedMaterials;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TSoftObjectPtr<UObject> ShelterRequirementIcon;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FText ShelterRequirementText;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) int32 ConstructionXPOnBuild = 0;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FGameplayTag PieceTag;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) bool bIgnoreAutomaticUnlocks = false;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) bool bOnlyAvailableToHost = false;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FDataTableRowHandle BuildingStabilityProfileRowHandle;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FBuildingPieceProxyData BuildingPieceProxyData;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) int32 BuildingPieceDataIndex = 0;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FDataTableRowHandle BuildXpEvent;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TArray<TObjectPtr<UObject>> PlacementPlayerHooks;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TArray<TObjectPtr<UObject>> SelectionPlayerHooks;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TArray<TObjectPtr<UObject>> BuildingPieceValidationTests;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TObjectPtr<UObject> EntitlementRequiredToUse;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) EBuildingPieceRepresentationCategory RepresentationCategory =
		EBuildingPieceRepresentationCategory::IndividuallyReplicatedAndPersistedActor;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) bool bShouldBeVisibleFromFarAway = false;
};
