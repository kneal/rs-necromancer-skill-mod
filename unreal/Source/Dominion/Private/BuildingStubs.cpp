#include "BuildingStubs.h"
#include "Components/BoxComponent.h"
#include "Components/StaticMeshComponent.h"

ABaseBuildingActor::ABaseBuildingActor()
{
	USceneComponent* Root = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
	RootComponent = Root;
	UBoxComponent* Box = CreateDefaultSubobject<UBoxComponent>(TEXT("BoxComponent"));
	Box->SetupAttachment(Root);
	Collider = Box;
	UStaticMeshComponent* Mesh = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Mesh"));
	Mesh->SetupAttachment(Root);
	StaticMesh = Mesh;
}
