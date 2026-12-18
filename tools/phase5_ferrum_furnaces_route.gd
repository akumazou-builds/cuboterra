extends RefCounted
## Dados de QA da travessia Ferruginosas → Fornalhas na seed de referência.
## Não é procura de caminhos em jogo. Pontos são células aos pés, e uma
## mudança de +1 em Y pede salto seguido de assentamento nesse patamar.
const SEED := 1557406479
const START := Vector3i(-194, 9, 577)
const SEAL_APPROACH := Vector3i(-195, 9, 570)
const REGION_WEST := Vector2i(-2, 4)
const REGION_EAST := Vector2i(-1, 4)
const CROSSING := Vector3i(-128, 14, 555)
const WEST_GALLERY := Vector3i(-103, 16, 560)
const ALTAR_BRANCH := Vector3i(-97, 14, 560)
const ALTAR_APPROACH := Vector3i(-97, 14, 558)
const ALTAR := Vector3i(-96, 14, 558)
const ALTAR_BRANCH_INDEX := 132

# 0-based: 11/12 e 120/121 têm subidas consecutivas. Em 94 cruza
# região no mesmo Y; 95 sobe na coluna seguinte. 126 chega ao ponto
# usado no antigo corte do gate, sem colocação/remoção de nenhum bloco.
const CORRIDOR: Array[Vector3i] = [
    Vector3i(-194, 9, 577), Vector3i(-194, 9, 578), Vector3i(-194, 9, 579), Vector3i(-194, 10, 580),
    Vector3i(-193, 10, 580), Vector3i(-192, 10, 580), Vector3i(-191, 10, 580), Vector3i(-190, 10, 580),
    Vector3i(-189, 11, 580), Vector3i(-188, 11, 580), Vector3i(-187, 11, 580), Vector3i(-186, 12, 580),
    Vector3i(-185, 13, 580), Vector3i(-184, 13, 580), Vector3i(-183, 13, 580), Vector3i(-182, 13, 580),
    Vector3i(-181, 13, 580), Vector3i(-180, 13, 580), Vector3i(-179, 14, 580), Vector3i(-178, 14, 580),
    Vector3i(-177, 14, 580), Vector3i(-176, 15, 580), Vector3i(-175, 15, 580), Vector3i(-174, 15, 580),
    Vector3i(-173, 16, 580), Vector3i(-172, 16, 580), Vector3i(-171, 16, 580), Vector3i(-170, 15, 580),
    Vector3i(-169, 15, 580), Vector3i(-168, 15, 580), Vector3i(-168, 16, 579), Vector3i(-167, 16, 579),
    Vector3i(-166, 16, 579), Vector3i(-165, 15, 579), Vector3i(-164, 15, 579), Vector3i(-164, 16, 578),
    Vector3i(-163, 16, 578), Vector3i(-162, 15, 578), Vector3i(-161, 15, 578), Vector3i(-161, 16, 577),
    Vector3i(-160, 16, 577), Vector3i(-159, 15, 577), Vector3i(-159, 16, 576), Vector3i(-158, 16, 576),
    Vector3i(-157, 15, 576), Vector3i(-157, 16, 575), Vector3i(-156, 16, 575), Vector3i(-155, 15, 575),
    Vector3i(-155, 16, 574), Vector3i(-154, 15, 574), Vector3i(-153, 15, 574), Vector3i(-153, 16, 573),
    Vector3i(-152, 15, 573), Vector3i(-152, 16, 572), Vector3i(-151, 15, 572), Vector3i(-150, 15, 572),
    Vector3i(-150, 16, 571), Vector3i(-149, 15, 571), Vector3i(-149, 16, 570), Vector3i(-148, 15, 570),
    Vector3i(-147, 15, 570), Vector3i(-147, 16, 569), Vector3i(-146, 15, 569), Vector3i(-146, 16, 568),
    Vector3i(-145, 15, 568), Vector3i(-145, 16, 567), Vector3i(-144, 15, 567), Vector3i(-143, 15, 567),
    Vector3i(-143, 15, 566), Vector3i(-142, 15, 566), Vector3i(-141, 14, 566), Vector3i(-141, 14, 565),
    Vector3i(-141, 15, 564), Vector3i(-140, 14, 564), Vector3i(-140, 15, 563), Vector3i(-139, 14, 563),
    Vector3i(-138, 14, 563), Vector3i(-138, 14, 562), Vector3i(-137, 14, 562), Vector3i(-137, 15, 561),
    Vector3i(-136, 14, 561), Vector3i(-136, 15, 560), Vector3i(-135, 14, 560), Vector3i(-135, 15, 559),
    Vector3i(-134, 14, 559), Vector3i(-133, 14, 559), Vector3i(-133, 14, 558), Vector3i(-132, 14, 558),
    Vector3i(-132, 15, 557), Vector3i(-131, 14, 557), Vector3i(-131, 15, 556), Vector3i(-130, 14, 556),
    Vector3i(-129, 14, 556), Vector3i(-129, 14, 555), Vector3i(-128, 14, 555), Vector3i(-128, 15, 554),
    Vector3i(-127, 14, 554), Vector3i(-126, 14, 554), Vector3i(-125, 14, 554), Vector3i(-124, 14, 554),
    Vector3i(-123, 14, 554), Vector3i(-122, 14, 554), Vector3i(-121, 14, 554), Vector3i(-120, 14, 554),
    Vector3i(-119, 14, 554), Vector3i(-118, 14, 554), Vector3i(-117, 14, 554), Vector3i(-116, 14, 554),
    Vector3i(-115, 14, 554), Vector3i(-114, 14, 554), Vector3i(-113, 14, 554), Vector3i(-112, 15, 554),
    Vector3i(-111, 15, 554), Vector3i(-110, 15, 554), Vector3i(-109, 16, 554), Vector3i(-108, 16, 554),
    Vector3i(-107, 16, 554), Vector3i(-106, 15, 554), Vector3i(-105, 15, 554), Vector3i(-104, 15, 554),
    Vector3i(-104, 16, 555), Vector3i(-104, 17, 556), Vector3i(-104, 16, 557), Vector3i(-104, 16, 558),
    Vector3i(-104, 16, 559), Vector3i(-104, 16, 560), Vector3i(-103, 16, 560), Vector3i(-102, 15, 560),
    Vector3i(-101, 15, 560), Vector3i(-100, 15, 560), Vector3i(-99, 15, 560), Vector3i(-98, 14, 560),
    Vector3i(-97, 14, 560), Vector3i(-96, 14, 560), Vector3i(-95, 14, 560), Vector3i(-94, 14, 560),
    Vector3i(-93, 14, 560), Vector3i(-92, 14, 560), Vector3i(-91, 14, 560), Vector3i(-90, 14, 560),
    Vector3i(-89, 14, 560), Vector3i(-88, 14, 560), Vector3i(-87, 14, 560), Vector3i(-86, 13, 560),
]


static func corridor_to_furnace() -> Array[Vector3i]:
    return CORRIDOR.duplicate()


static func corridor_to_altar() -> Array[Vector3i]:
    var out := CORRIDOR.slice(0, ALTAR_BRANCH_INDEX + 1)
    out.append(Vector3i(-97, 14, 559))
    out.append(ALTAR_APPROACH)
    out.append(ALTAR)
    return out


static func from_ferrum_reward() -> Array[Vector3i]:
    var out: Array[Vector3i] = []
    # O retorno pós-coleta da cadeia termina antes do pedestal (y=9).
    # Depois de recolher o selo, essa faixa seca ao sul liga ao tronco.
    for z in range(SEAL_APPROACH.z, START.z + 1):
        out.append(Vector3i(SEAL_APPROACH.x, SEAL_APPROACH.y, z))
    out.append_array(corridor_to_altar())
    return out
