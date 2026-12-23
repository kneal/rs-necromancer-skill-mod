// Stubs of the game's damage classes, so the cooking project can make a DamageModifier Blueprint (the friendly-fire
// guard, 2026-12-23). Names and fields from the usmap (CL-271820); ModifyDamage's parameters from the game's own
// cooked BP_DamageModifier_ExcludeAIDamage. A cooked Blueprint names these by path and the game resolves them to its
// own classes, so only names, field types and parameter order matter; the classes' parents are simplified.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Components/ActorComponent.h"
#include "GameFramework/Character.h"
#include "GameplayTagContainer.h"
#include "DamageStubs.generated.h"

UENUM(BlueprintType)
enum class EStatusEffectType : uint8
{
	None, Poison, Burning, Bleeding, Shock, Starvation, Dehydration, Toxicity, Scorch
};

USTRUCT(BlueprintType)
struct FTypeDamage
{
	GENERATED_BODY()
	UPROPERTY(EditAnywhere, BlueprintReadWrite) EStatusEffectType StatusEffect = EStatusEffectType::None;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FGameplayTagContainer Types;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) float Amount = 0.f;
};

USTRUCT(BlueprintType)
struct FHealthComponentIncomingDamageInfo
{
	GENERATED_BODY()
	UPROPERTY(EditAnywhere, BlueprintReadWrite) float Amount = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TObjectPtr<UObject> Instigator;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TObjectPtr<UObject> Source;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FGameplayTagContainer DamageTypeTags;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) FVector Location = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadWrite) int32 AttackProperties = 0;
};

UCLASS(Blueprintable, BlueprintType)
class DOMINION_API UDamageModifier : public UDataAsset
{
	GENERATED_BODY()
public:
	UFUNCTION(BlueprintNativeEvent, BlueprintCallable)
	float ModifyDamage(float InModifiedAmount, const FHealthComponentIncomingDamageInfo& DamageInfo,
		const TArray<FTypeDamage>& AllTypeDamages, FGameplayTag& OutOptionalMessageTag) const;
	virtual float ModifyDamage_Implementation(float InModifiedAmount, const FHealthComponentIncomingDamageInfo& DamageInfo,
		const TArray<FTypeDamage>& AllTypeDamages, FGameplayTag& OutOptionalMessageTag) const { return InModifiedAmount; }
};

// The game's is JgxSingleNativeComponentHostComponent : ActorComponent; the parent doesn't matter for a path.
UCLASS(Blueprintable, BlueprintType)
class DOMINION_API UDamageComponent : public UActorComponent
{
	GENERATED_BODY()
public:
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TArray<TObjectPtr<UDamageModifier>> DamageModifiers;
};

UCLASS(Blueprintable, BlueprintType)
class DOMINION_API UAiDamageComponent : public UDamageComponent
{
	GENERATED_BODY()
};

UCLASS(Blueprintable, BlueprintType)
class DOMINION_API ADominionCharacterBase : public ACharacter
{
	GENERATED_BODY()
};

UCLASS(Blueprintable, BlueprintType)
class DOMINION_API ADominionAICharacter : public ADominionCharacterBase
{
	GENERATED_BODY()
public:
	UPROPERTY(EditAnywhere, BlueprintReadWrite) TObjectPtr<UAiDamageComponent> AiDamageComponent;
};
