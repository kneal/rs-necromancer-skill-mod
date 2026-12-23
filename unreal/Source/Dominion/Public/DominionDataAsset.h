// Stub of the game's /Script/Dominion.DominionDataAsset. The cook writes fields by position (unversioned), so these
// must match the game exactly, in this order: usmap CL-271820, DominionDataAsset : DataAsset (propcount 4).
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "DominionDataAsset.generated.h"

UCLASS(BlueprintType)
class DOMINION_API UDominionDataAsset : public UDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	FString PersistenceID;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	FString InternalName;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	bool bSoftDeleted = false;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	TObjectPtr<UObject> MigrationDataAsset;
};
