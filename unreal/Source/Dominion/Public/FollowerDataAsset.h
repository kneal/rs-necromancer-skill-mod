// Stub of the game's /Script/Dominion.FollowerDataAsset, in the usmap's order (CL-271820, propcount 5). FollowerClass
// is a soft class in the game (RuneSchema writes it with SetSoftClassPropertyValueFromJsonValue); on disk it is a
// soft object path either way.
#pragma once

#include "CoreMinimal.h"
#include "DominionDataAsset.h"
#include "FollowerDataAsset.generated.h"

UCLASS(BlueprintType)
class DOMINION_API UFollowerDataAsset : public UDominionDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	TSoftClassPtr<AActor> FollowerClass;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	float FollowerLifetime = 0.f;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	float FollowerCooldown = 0.f;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	int32 FollowerPowerLevel = 0;

	UPROPERTY(EditAnywhere, BlueprintReadWrite)
	TObjectPtr<UObject> EffectToApplyDuringSummon;
};
