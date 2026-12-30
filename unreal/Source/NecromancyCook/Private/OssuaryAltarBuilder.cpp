// The Ossuary Altar's actor (P28, 2026-12-29): a Blueprint child of the game's BP_Crafting_Rune_Altar, so it keeps the
// altar's crafting screen and interaction, with its own mesh, collider, parts and crafting row. Python can't reach SCS
// nodes' ids or a child's overrides of inherited components, so it's done here. Engine source: an override is matched
// by the owner class and the SCS node's VariableGuid (InheritableComponentHandler.cpp, FComponentKey::Match).
#include "NecromancyCookLibrary.h"
#include "BuildingStubs.h"
#include "AssetRegistry/AssetRegistryModule.h"
#include "Components/BoxComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/BlueprintGeneratedClass.h"
#include "Engine/InheritableComponentHandler.h"
#include "Engine/SCS_Node.h"
#include "Engine/SimpleConstructionScript.h"
#include "Kismet2/BlueprintEditorUtils.h"
#include "Kismet2/CompilerResultsLog.h"
#include "Kismet2/KismetEditorUtilities.h"
#include "Misc/FileHelper.h"
#include "UObject/UObjectIterator.h"

namespace
{
	USceneComponent* NativePart(UBlueprint* BP, FName Name)
	{
		UObject* CDO = BP && BP->GeneratedClass ? BP->GeneratedClass->GetDefaultObject() : nullptr;
		return CDO ? Cast<USceneComponent>(CDO->GetDefaultSubobjectByName(Name)) : nullptr;
	}

	USCS_Node* FindInheritedNode(UBlueprint* BP, FName Variable)
	{
		for (UClass* C = BP->ParentClass; C; C = C->GetSuperClass())
		{
			if (UBlueprintGeneratedClass* G = Cast<UBlueprintGeneratedClass>(C))
			{
				if (G->SimpleConstructionScript)
				{
					if (USCS_Node* N = G->SimpleConstructionScript->FindSCSNode(Variable)) return N;
				}
			}
		}
		return nullptr;
	}
}

UBlueprint* UNecromancyCookLibrary::MakeBlueprint(UClass* Parent, const FString& PackagePath, FString& OutLog)
{
	if (!Parent) { OutLog += TEXT("no parent class\n"); return nullptr; }
	UPackage* Package = CreatePackage(*PackagePath);
	const FName Name(*FPackageName::GetShortName(PackagePath));
	UBlueprint* BP = FKismetEditorUtilities::CreateBlueprint(Parent, Package, Name, BPTYPE_Normal, UBlueprint::StaticClass(),
		UBlueprintGeneratedClass::StaticClass(), NAME_None);
	if (!BP) { OutLog += TEXT("CreateBlueprint failed\n"); return nullptr; }
	FAssetRegistryModule::AssetCreated(BP);
	OutLog += FString::Printf(TEXT("made %s : %s\n"), *BP->GetPathName(), *Parent->GetPathName());
	return BP;
}

UActorComponent* UNecromancyCookLibrary::AddComponent(UBlueprint* BP, UClass* ComponentClass, FName VariableName,
	const FString& Guid, FName NativeParent, FString& OutLog)
{
	if (!BP || !BP->SimpleConstructionScript || !ComponentClass) { OutLog += TEXT("AddComponent: bad input\n"); return nullptr; }
	USimpleConstructionScript* SCS = BP->SimpleConstructionScript;
	USCS_Node* Node = SCS->CreateNode(ComponentClass, VariableName);
	if (!Guid.IsEmpty())
	{
		FGuid Id;
		if (!FGuid::Parse(Guid, Id)) { OutLog += FString::Printf(TEXT("bad guid %s\n"), *Guid); return nullptr; }
		Node->VariableGuid = Id;
	}
	SCS->AddNode(Node);
	if (!NativeParent.IsNone())
	{
		USceneComponent* Parent = NativePart(BP, NativeParent);
		if (!Parent) { OutLog += FString::Printf(TEXT("no native part %s\n"), *NativeParent.ToString()); return nullptr; }
		Node->SetParent(Parent);
	}
	OutLog += FString::Printf(TEXT("component %s (%s) guid=%s parent=%s\n"), *Node->GetVariableName().ToString(),
		*ComponentClass->GetName(), *Node->VariableGuid.ToString(), *NativeParent.ToString());
	return Node->ComponentTemplate;
}

bool UNecromancyCookLibrary::AddMeshPart(UBlueprint* BP, FName VariableName, FName NativeParent, UStaticMesh* Mesh,
	const FTransform& Transform, const TArray<UMaterialInterface*>& Materials, bool bCollision, bool bAbsoluteRotation, FString& OutLog)
{
	UStaticMeshComponent* C = Cast<UStaticMeshComponent>(AddComponent(BP, UStaticMeshComponent::StaticClass(), VariableName,
		FString(), NativeParent, OutLog));
	if (!C || !Mesh) { OutLog += FString::Printf(TEXT("mesh part %s failed\n"), *VariableName.ToString()); return false; }
	C->SetStaticMesh(Mesh);
	C->SetRelativeTransform_Direct(Transform);
	for (int32 i = 0; i < Materials.Num(); ++i)
	{
		if (Materials[i]) C->SetMaterial(i, Materials[i]);
	}
	if (!bCollision)
	{
		C->SetCollisionProfileName(UCollisionProfile::NoCollision_ProfileName);
		C->SetGenerateOverlapEvents(false);
	}
	C->SetUsingAbsoluteRotation(bAbsoluteRotation);
	C->CastShadow = true;
	return true;
}

bool UNecromancyCookLibrary::AddPointLightPart(UBlueprint* BP, FName VariableName, FName NativeParent, const FVector& Location,
	const FLinearColor& Color, float Intensity, float Radius, FString& OutLog)
{
	UPointLightComponent* L = Cast<UPointLightComponent>(AddComponent(BP, UPointLightComponent::StaticClass(), VariableName,
		FString(), NativeParent, OutLog));
	if (!L) return false;
	L->SetRelativeLocation_Direct(Location);
	L->SetLightColor(Color);
	L->Intensity = Intensity;
	L->AttenuationRadius = Radius;
	L->SetCastShadows(false);
	return true;
}

bool UNecromancyCookLibrary::SetCraftingRow(UBlueprint* BP, FName ComponentVariable, bool bOverrideInherited, UDataTable* Table,
	FName Row, FString& OutLog)
{
	if (!BP) return false;
	UCraftingStationComponent* C = nullptr;
	if (bOverrideInherited)
	{
		USCS_Node* Inherited = FindInheritedNode(BP, ComponentVariable);
		if (!Inherited) { OutLog += FString::Printf(TEXT("no inherited %s\n"), *ComponentVariable.ToString()); return false; }
		UInheritableComponentHandler* ICH = BP->GetInheritableComponentHandler(true);
		const FComponentKey Key(Inherited);
		C = Cast<UCraftingStationComponent>(ICH->CreateOverridenComponentTemplate(Key));
		OutLog += FString::Printf(TEXT("override of %s from %s guid=%s -> %s\n"), *ComponentVariable.ToString(),
			*GetNameSafe(Key.GetComponentOwner()), *Key.GetAssociatedGuid().ToString(), *GetPathNameSafe(C));
	}
	else if (USCS_Node* Own = BP->SimpleConstructionScript ? BP->SimpleConstructionScript->FindSCSNode(ComponentVariable) : nullptr)
	{
		C = Cast<UCraftingStationComponent>(Own->ComponentTemplate);
	}
	if (!C) { OutLog += TEXT("no crafting component template\n"); return false; }
	C->CraftingDataRowHandle.DataTable = Table;
	C->CraftingDataRowHandle.RowName = Row;
	OutLog += FString::Printf(TEXT("row %s:%s\n"), *GetNameSafe(Table), *Row.ToString());
	return true;
}

bool UNecromancyCookLibrary::CompileBlueprint(UBlueprint* BP, FString& OutLog)
{
	if (!BP) return false;
	FCompilerResultsLog Results;
	FKismetEditorUtilities::CompileBlueprint(BP, EBlueprintCompileOptions::None, &Results);
	for (const TSharedRef<FTokenizedMessage>& M : Results.Messages) { OutLog += M->ToText().ToString() + TEXT("\n"); }
	OutLog += FString::Printf(TEXT("compiled %s: %d error(s), %d warning(s)\n"), *BP->GetName(), Results.NumErrors, Results.NumWarnings);
	return Results.NumErrors == 0 && BP->Status != BS_Error;
}

bool UNecromancyCookLibrary::SetDefaultMesh(UBlueprint* BP, FName Part, UStaticMesh* Mesh, FString& OutLog)
{
	UStaticMeshComponent* C = Cast<UStaticMeshComponent>(NativePart(BP, Part));
	if (!C) { OutLog += FString::Printf(TEXT("no mesh part %s\n"), *Part.ToString()); return false; }
	C->Modify();
	C->SetStaticMesh(Mesh);
	BP->MarkPackageDirty();
	OutLog += FString::Printf(TEXT("%s mesh=%s\n"), *Part.ToString(), *GetPathNameSafe(Mesh));
	return true;
}

bool UNecromancyCookLibrary::SetDefaultBox(UBlueprint* BP, FName Part, const FVector& Extent, const FVector& Location,
	const FVector& Scale, FString& OutLog)
{
	UBoxComponent* C = Cast<UBoxComponent>(NativePart(BP, Part));
	if (!C) { OutLog += FString::Printf(TEXT("no box part %s\n"), *Part.ToString()); return false; }
	C->Modify();
	C->SetBoxExtent(Extent, false);
	C->SetRelativeLocation_Direct(Location);
	C->SetRelativeScale3D_Direct(Scale);
	BP->MarkPackageDirty();
	OutLog += FString::Printf(TEXT("%s extent=%s at=%s scale=%s\n"), *Part.ToString(), *Extent.ToString(), *Location.ToString(),
		*Scale.ToString());
	return true;
}

FString UNecromancyCookLibrary::DescribeBlueprint(UBlueprint* BP)
{
	if (!BP) return TEXT("none");
	FString S = FString::Printf(TEXT("%s parent=%s\n"), *BP->GetPathName(), *GetPathNameSafe(BP->ParentClass));
	if (BP->SimpleConstructionScript)
	{
		for (USCS_Node* N : BP->SimpleConstructionScript->GetAllNodes())
		{
			S += FString::Printf(TEXT("  node %s %s guid=%s parent=%s native=%d\n"), *N->GetVariableName().ToString(),
				*GetNameSafe(N->ComponentClass), *N->VariableGuid.ToString(), *N->ParentComponentOrVariableName.ToString(),
				N->bIsParentComponentNative ? 1 : 0);
		}
	}
	if (UInheritableComponentHandler* ICH = BP->GetInheritableComponentHandler(false))
	{
		TArray<UActorComponent*> Templates;
		ICH->GetAllTemplates(Templates);
		for (UActorComponent* T : Templates)
		{
			FString Extra;
			if (UCraftingStationComponent* C = Cast<UCraftingStationComponent>(T))
			{
				Extra = FString::Printf(TEXT(" row=%s:%s"), *GetNameSafe(C->CraftingDataRowHandle.DataTable),
					*C->CraftingDataRowHandle.RowName.ToString());
			}
			S += FString::Printf(TEXT("  override %s (%s)%s\n"), *T->GetName(), *GetNameSafe(T->GetArchetype()), *Extra);
		}
	}
	if (UStaticMeshComponent* M = Cast<UStaticMeshComponent>(NativePart(BP, TEXT("Mesh"))))
	{
		S += FString::Printf(TEXT("  Mesh=%s\n"), *GetPathNameSafe(M->GetStaticMesh()));
	}
	if (UBoxComponent* B = Cast<UBoxComponent>(NativePart(BP, TEXT("BoxComponent"))))
	{
		S += FString::Printf(TEXT("  BoxComponent extent=%s at=%s scale=%s\n"), *B->GetUnscaledBoxExtent().ToString(),
			*B->GetRelativeLocation().ToString(), *B->GetRelativeScale3D().ToString());
	}
	return S;
}

FString UNecromancyCookLibrary::DescribeCookedLayout(UStruct* Struct)
{
	if (!Struct) return TEXT("none");
	FString S;
	int32 I = 0;
	for (FProperty* P = Struct->PropertyLink; P; P = P->PropertyLinkNext)
	{
		if (P->IsEditorOnlyProperty()) continue;
		for (int32 E = 0; E < P->ArrayDim; ++E)
		{
			S += FString::Printf(TEXT("%d %s %s\n"), I++, *P->GetOwnerStruct()->GetName(), *P->GetName());
		}
	}
	return S;
}

int32 UNecromancyCookLibrary::WriteAllCookedLayouts(const FString& Path)
{
	FString S;
	int32 N = 0;
	for (TObjectIterator<UStruct> It; It; ++It)
	{
		UStruct* Struct = *It;
		if (Cast<UFunction>(Struct)) continue;
		const FString Package = Struct->GetOutermost()->GetName();
		if (!Package.StartsWith(TEXT("/Script/")) && !Package.StartsWith(TEXT("/Game/Mods/Necromancy/"))) continue;
		S += FString::Printf(TEXT("## %s : %s\n"), *Struct->GetName(), *GetNameSafe(Struct->GetSuperStruct()));
		S += DescribeCookedLayout(Struct);
		++N;
	}
	FFileHelper::SaveStringToFile(S, *Path);
	return N;
}
