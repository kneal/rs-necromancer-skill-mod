// Stubs of the game's building actor and crafting component, so the cooking project can make the Ossuary Altar's own
// actor: a Blueprint child of the game's BP_Crafting_Rune_Altar (P28, 2026-12-29). Names and field order from the
// usmap (CL-271820); native component names from the game's cooked BP_Crafting_Rune_Altar (its default object
// overrides the subobjects Root, BoxComponent and Mesh).
//
// Only values our child changes are cooked, by their field position, so a stub field that our child never changes may
// be a placeholder of another type. Its position still counts, so the count and order match the usmap.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Components/ActorComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/DataTable.h"
#include "BuildingStubs.generated.h"

DECLARE_DYNAMIC_MULTICAST_DELEGATE(FNecromancyStubEvent);

// Row type of the game's DT_CraftingStationsDataTable, only so the editor can hold a stand-in of that table to link
// to. Fields left out: the stand-in is never cooked into our pak, and the game has the real table.
USTRUCT(BlueprintType)
struct FCraftingStationDataTableRow : public FTableRowBase
{
	GENERATED_BODY()
};

// usmap: CraftingStationComponent : ActorComponent, propcount 14.
UCLASS(Blueprintable, BlueprintType, meta = (BlueprintSpawnableComponent))
class DOMINION_API UCraftingStationComponent : public UActorComponent
{
	GENERATED_BODY()
public:
	UPROPERTY(BlueprintAssignable) FNecromancyStubEvent OnCraftingStatusChange;                 // [0]
	UPROPERTY(BlueprintAssignable) FNecromancyStubEvent OnCraftedItemsWithBuffTags;             // [1]
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FDataTableRowHandle CraftingDataRowHandle;      // [2]
	UPROPERTY() int32 CraftingDataRowCached = 0;              // [3] game: Optional<CraftingStationDataTableRow>
	UPROPERTY() TArray<int32> CachedLabeledRecipes;           // [4] game: Array<LabeledCraftableCategory>
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FText DisplayName;                              // [5]
	UPROPERTY(EditAnywhere) bool bHaveRepairOption = false;                                     // [6]
	UPROPERTY(EditAnywhere) bool bHaveMasterworkOption = false;                                 // [7]
	UPROPERTY(EditAnywhere) bool bIsVendor = false;                                             // [8]
	UPROPERTY(EditAnywhere) bool bHasVendorLevelReputationThresholds = false;                   // [9]
	UPROPERTY() TObjectPtr<UObject> VendorHeaderImage;                                          // [10]
	UPROPERTY() TMap<FName, int32> ActiveBuffs;               // [11] game: Map<GameplayTag, CraftingStationActiveBuff>
	UPROPERTY() TMap<FName, TObjectPtr<UObject>> ItemBuffTagAttributeMappings;  // [12] game: Map<GameplayTag, Object>
	UPROPERTY() TArray<TObjectPtr<UObject>> ValidRecipes;                                       // [13]
};

// usmap: BaseBuildingActor : Actor, propcount 29. Only the two fields that point at its native parts are here: the
// editor saves a default object's part only when a field points at it, so without them our dais mesh and box size
// were lost on save. The game's order differs (Collider is [13], StaticMesh [14]); tools/cooked_layout.py renumbers
// cooked fields by name to the game's order, so only the names and types must match. Native parts keep the game's
// names: Root, BoxComponent (the Collider) and Mesh (the StaticMesh).
UCLASS(Blueprintable, BlueprintType)
class DOMINION_API ABaseBuildingActor : public AActor
{
	GENERATED_BODY()
public:
	ABaseBuildingActor();

	UPROPERTY(VisibleAnywhere) TObjectPtr<class UBoxComponent> Collider;            // game [13] Object
	UPROPERTY(VisibleAnywhere) TObjectPtr<class UStaticMeshComponent> StaticMesh;   // game [14] Object
};

// usmap: BuildingSkeletalMeshComponent : SkeletalMeshComponent, propcount 0. The Cooking Bench's stove
// (SK_Cooking_Range_01) is one; the stand-in Cooking Bench needs the class so our altar can hide that part (P28 run 2).
UCLASS(Blueprintable, BlueprintType, meta = (BlueprintSpawnableComponent))
class DOMINION_API UBuildingSkeletalMeshComponent : public USkeletalMeshComponent
{
	GENERATED_BODY()
};
