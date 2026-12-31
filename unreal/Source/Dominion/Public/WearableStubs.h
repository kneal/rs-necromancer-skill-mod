// Stubs of the game's cape mesh data (P29 step 3, 2026-12-31), so we can cook our own Skillcape look. Fields from the
// usmap (CL-271820): PlayerCustomizationMesh : DataAsset (SoftSkeletalMesh, SoftAnimBlueprintClass) and
// WearableEquipmentMeshData : PlayerCustomizationMesh (Materials, OpacityMask, MaterialSectionsToHide). The game's
// capes set only SoftSkeletalMesh and Materials (decoded from ITEM_Cape_Skillcape_Runecrafting_MeshData_Male).
// MaterialSectionsToHide is left out: its struct needs the game's EMeshSlot enum, and our capes don't use it;
// tools/cooked_layout.py numbers fields by name, so a missing field is never written.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "WearableStubs.generated.h"

UCLASS(BlueprintType)
class DOMINION_API UPlayerCustomizationMesh : public UDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	TSoftObjectPtr<UObject> SoftSkeletalMesh;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	TSoftObjectPtr<UObject> SoftAnimBlueprintClass;
};

UCLASS(BlueprintType)
class DOMINION_API UWearableEquipmentMeshData : public UPlayerCustomizationMesh
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	TArray<TSoftObjectPtr<UObject>> Materials;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	TSoftObjectPtr<UObject> OpacityMask;
};
