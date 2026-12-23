// Builds BP_Necromancy_NoFriendlyFire's graph (see NecromancyCookLibrary.h). Its shape follows the game's own
// BP_DamageModifier_ExcludeAIDamage (cast DamageInfo.Instigator to DominionAICharacter), plus the "carries me too" test.
#include "NecromancyCookLibrary.h"
#include "DamageStubs.h"
#include "AssetRegistry/AssetRegistryModule.h"
#include "EdGraphSchema_K2.h"
#include "Engine/BlueprintGeneratedClass.h"
#include "K2Node_BreakStruct.h"
#include "K2Node_CallArrayFunction.h"
#include "K2Node_CallFunction.h"
#include "K2Node_CallParentFunction.h"
#include "K2Node_DynamicCast.h"
#include "K2Node_FunctionEntry.h"
#include "K2Node_FunctionResult.h"
#include "K2Node_Self.h"
#include "K2Node_VariableGet.h"
#include "Kismet/KismetArrayLibrary.h"
#include "Kismet/KismetMathLibrary.h"
#include "Kismet2/BlueprintEditorUtils.h"
#include "Kismet2/CompilerResultsLog.h"
#include "Kismet2/KismetEditorUtilities.h"

namespace
{
	template <typename T>
	T* AddNode(UEdGraph& Graph, int32 X, int32 Y, TFunctionRef<void(T*)> Setup)
	{
		FGraphNodeCreator<T> Creator(Graph);
		T* Node = Creator.CreateNode();
		Node->NodePosX = X;
		Node->NodePosY = Y;
		Setup(Node);
		Creator.Finalize();
		return Node;
	}

	UEdGraphPin* FirstPin(UEdGraphNode* Node, EEdGraphPinDirection Direction, FName Category)
	{
		for (UEdGraphPin* Pin : Node->Pins)
		{
			if (Pin->Direction == Direction && Pin->PinType.PinCategory == Category) return Pin;
		}
		return nullptr;
	}
}

UBlueprint* UNecromancyCookLibrary::BuildNoFriendlyFireModifier(const FString& PackagePath, FString& OutLog)
{
	const UEdGraphSchema_K2* K2 = GetDefault<UEdGraphSchema_K2>();
	bool bOk = true;
	auto Link = [&](UEdGraphPin* A, UEdGraphPin* B, const TCHAR* What)
	{
		if (!A || !B) { OutLog += FString::Printf(TEXT("missing pin: %s\n"), What); bOk = false; return; }
		if (!K2->TryCreateConnection(A, B)) { OutLog += FString::Printf(TEXT("can't link: %s\n"), What); bOk = false; return; }
		OutLog += FString::Printf(TEXT("linked: %s\n"), What);
	};

	UPackage* Package = CreatePackage(*PackagePath);
	const FName Name(*FPackageName::GetShortName(PackagePath));
	UBlueprint* BP = FKismetEditorUtilities::CreateBlueprint(UDamageModifier::StaticClass(), Package, Name, BPTYPE_Normal,
		UBlueprint::StaticClass(), UBlueprintGeneratedClass::StaticClass(), NAME_None);
	if (!BP) { OutLog += TEXT("CreateBlueprint failed\n"); return nullptr; }
	FAssetRegistryModule::AssetCreated(BP);

	// An override: the signature comes from the class that declares it (a UFunction here makes a new function instead).
	UEdGraph* Graph = FBlueprintEditorUtils::CreateNewGraph(BP, TEXT("ModifyDamage"), UEdGraph::StaticClass(), UEdGraphSchema_K2::StaticClass());
	FBlueprintEditorUtils::AddFunctionGraph<UClass>(BP, Graph, /*bIsUserCreated=*/false, UDamageModifier::StaticClass());

	// Overriding a native event adds a "call the parent" node; ours replaces the parent's answer, so it goes.
	TArray<UK2Node_CallParentFunction*> ParentCalls;
	Graph->GetNodesOfClass(ParentCalls);
	for (UK2Node_CallParentFunction* Node : ParentCalls) { FBlueprintEditorUtils::RemoveNode(BP, Node, /*bDontRecompile=*/true); }
	OutLog += FString::Printf(TEXT("removed %d parent call node(s)\n"), ParentCalls.Num());

	UK2Node_FunctionEntry* Entry = nullptr;
	UK2Node_FunctionResult* Result = nullptr;
	for (UEdGraphNode* Node : Graph->Nodes)
	{
		if (UK2Node_FunctionEntry* E = Cast<UK2Node_FunctionEntry>(Node)) Entry = E;
		if (UK2Node_FunctionResult* R = Cast<UK2Node_FunctionResult>(Node)) Result = R;
	}
	if (!Entry || !Result) { OutLog += TEXT("override graph has no entry or result node\n"); return nullptr; }
	Result->NodePosX = 1600;

	UK2Node_BreakStruct* Break = AddNode<UK2Node_BreakStruct>(*Graph, 250, 150, [](UK2Node_BreakStruct* N)
		{ N->StructType = FHealthComponentIncomingDamageInfo::StaticStruct(); N->bMadeAfterOverridePinRemoval = true; });
	UK2Node_DynamicCast* CastNode = AddNode<UK2Node_DynamicCast>(*Graph, 550, 150, [](UK2Node_DynamicCast* N)
		{ N->TargetType = ADominionAICharacter::StaticClass(); N->SetPurity(true); });
	UK2Node_VariableGet* GetComponent = AddNode<UK2Node_VariableGet>(*Graph, 850, 150, [](UK2Node_VariableGet* N)
		{ N->VariableReference.SetExternalMember(TEXT("AiDamageComponent"), ADominionAICharacter::StaticClass()); });
	UK2Node_VariableGet* GetModifiers = AddNode<UK2Node_VariableGet>(*Graph, 1050, 150, [](UK2Node_VariableGet* N)
		{ N->VariableReference.SetExternalMember(TEXT("DamageModifiers"), UDamageComponent::StaticClass()); });
	UK2Node_Self* Self = AddNode<UK2Node_Self>(*Graph, 1050, 300, [](UK2Node_Self*) {});
	UK2Node_CallArrayFunction* Contains = AddNode<UK2Node_CallArrayFunction>(*Graph, 1250, 150, [](UK2Node_CallArrayFunction* N)
		{ N->SetFromFunction(UKismetArrayLibrary::StaticClass()->FindFunctionByName(TEXT("Array_Contains"))); });
	UK2Node_CallFunction* Select = AddNode<UK2Node_CallFunction>(*Graph, 1400, 0, [](UK2Node_CallFunction* N)
		{ N->SetFromFunction(UKismetMathLibrary::StaticClass()->FindFunctionByName(TEXT("SelectFloat"))); });

	Link(Entry->FindPin(UEdGraphSchema_K2::PN_Then), Result->FindPin(UEdGraphSchema_K2::PN_Execute), TEXT("entry -> result"));
	Link(Entry->FindPin(TEXT("DamageInfo")), FirstPin(Break, EGPD_Input, UEdGraphSchema_K2::PC_Struct), TEXT("DamageInfo -> break"));
	Link(Break->FindPin(TEXT("Instigator")), CastNode->GetCastSourcePin(), TEXT("Instigator -> cast"));
	Link(CastNode->GetCastResultPin(), GetComponent->FindPin(UEdGraphSchema_K2::PN_Self), TEXT("cast -> AiDamageComponent"));
	Link(GetComponent->FindPin(TEXT("AiDamageComponent")), GetModifiers->FindPin(UEdGraphSchema_K2::PN_Self), TEXT("AiDamageComponent -> DamageModifiers"));
	Link(GetModifiers->FindPin(TEXT("DamageModifiers")), Contains->FindPin(TEXT("TargetArray")), TEXT("DamageModifiers -> Contains"));
	Link(Self->FindPin(UEdGraphSchema_K2::PN_Self), Contains->FindPin(TEXT("ItemToFind")), TEXT("self -> Contains item"));
	Link(Contains->GetReturnValuePin(), Select->FindPin(TEXT("bPickA")), TEXT("Contains -> select"));
	Link(Entry->FindPin(TEXT("InModifiedAmount")), Select->FindPin(TEXT("B")), TEXT("InModifiedAmount -> select B"));
	Link(Select->GetReturnValuePin(), Result->FindPin(UEdGraphSchema_K2::PN_ReturnValue), TEXT("select -> return"));
	if (UEdGraphPin* A = Select->FindPin(TEXT("A"))) K2->TrySetDefaultValue(*A, TEXT("0.0"));

	FCompilerResultsLog Results;
	FKismetEditorUtilities::CompileBlueprint(BP, EBlueprintCompileOptions::None, &Results);
	for (const TSharedRef<FTokenizedMessage>& Message : Results.Messages) OutLog += Message->ToText().ToString() + TEXT("\n");
	OutLog += FString::Printf(TEXT("compiled: status %d, %d error(s), %d warning(s), links %s\n"),
		static_cast<int32>(BP->Status), Results.NumErrors, Results.NumWarnings, bOk ? TEXT("all made") : TEXT("MISSING"));
	Package->MarkPackageDirty();
	return BP;
}
