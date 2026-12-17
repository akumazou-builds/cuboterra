extends RefCounted
## Dados do playtest da fase 5. Não carregado pelo jogo. Rotas explicitam
## cada passo cardinal em mundo normal de seed 1557406479 / layout 2.
## Não existe busca de caminho nem teleporte no teste em execução.

const SEED := 1557406479
const MINE_REGION := Vector2i(-2, 2)
const GROTTO_REGION := Vector2i(-2, 3)
const RUST_REGION := Vector2i(-2, 4)
const RUST_SUPPORT := Vector3i(-191, 15, 584)


static func surface_to_mine(generator) -> Array[Vector3i]:
    var route: Array[Vector3i] = []
    if generator.seed_value != SEED or generator.cave_layout != 2:
        return route
    var access: Dictionary = generator.surface_access(MINE_REGION)
    if access.is_empty():
        return route
    route.append(access.outside)
    var slope: Array[Vector3i] = access.path
    for i in range(slope.size() - 1, -1, -1):
        route.append(slope[i])
    var at: Vector3i = route.back()
    var entry: Vector3i = access.entry
    var delta := entry - at
    if delta.y != 0 or (delta.x != 0 and delta.z != 0):
        route.clear()
        return route
    var direction := delta.sign()
    for _step in (absi(delta.x) + absi(delta.z)):
        at += direction
        route.append(at)
    return route


static func mine_to_grotto() -> Array[Vector3i]:
    return _MINE_TO_GROTTO.duplicate()


static func grotto_to_rust() -> Array[Vector3i]:
    return _GROTTO_TO_RUST.duplicate()


static func rust_to_wall() -> Array[Vector3i]:
    return _RUST_TO_WALL.duplicate()


const _MINE_TO_GROTTO: Array[Vector3i] = [
    Vector3i(-191, 18, 340), Vector3i(-190, 18, 340), Vector3i(-189, 18, 340),
    Vector3i(-188, 18, 340), Vector3i(-187, 18, 340), Vector3i(-186, 19, 340),
    Vector3i(-186, 18, 341), Vector3i(-185, 18, 341), Vector3i(-184, 17, 341),
    Vector3i(-183, 16, 341), Vector3i(-182, 15, 341), Vector3i(-181, 14, 341),
    Vector3i(-181, 13, 342), Vector3i(-182, 13, 342), Vector3i(-183, 13, 342),
    Vector3i(-184, 13, 342), Vector3i(-185, 13, 342), Vector3i(-186, 13, 342),
    Vector3i(-187, 13, 342), Vector3i(-188, 13, 342), Vector3i(-189, 13, 342),
    Vector3i(-190, 13, 342), Vector3i(-191, 13, 342), Vector3i(-191, 13, 343),
    Vector3i(-191, 14, 344), Vector3i(-191, 14, 345), Vector3i(-191, 14, 346),
    Vector3i(-191, 15, 347), Vector3i(-191, 15, 348), Vector3i(-191, 16, 349),
    Vector3i(-191, 17, 350), Vector3i(-192, 18, 350), Vector3i(-192, 19, 351),
    Vector3i(-192, 19, 352), Vector3i(-193, 20, 352), Vector3i(-193, 20, 353),
    Vector3i(-194, 21, 353), Vector3i(-194, 21, 354), Vector3i(-194, 20, 355),
    Vector3i(-195, 21, 355), Vector3i(-195, 20, 356), Vector3i(-196, 21, 356),
    Vector3i(-196, 21, 357), Vector3i(-196, 21, 358), Vector3i(-196, 20, 359),
    Vector3i(-197, 21, 359), Vector3i(-197, 21, 360), Vector3i(-197, 20, 361),
    Vector3i(-197, 20, 362), Vector3i(-198, 21, 362), Vector3i(-198, 20, 363),
    Vector3i(-198, 20, 364), Vector3i(-199, 21, 364), Vector3i(-199, 21, 365),
    Vector3i(-199, 21, 366), Vector3i(-199, 21, 367), Vector3i(-199, 21, 368),
    Vector3i(-200, 22, 368), Vector3i(-200, 22, 369), Vector3i(-200, 22, 370),
    Vector3i(-200, 21, 371), Vector3i(-200, 21, 372), Vector3i(-200, 21, 373),
    Vector3i(-200, 21, 374), Vector3i(-200, 20, 375), Vector3i(-200, 20, 376),
    Vector3i(-200, 20, 377), Vector3i(-200, 20, 378), Vector3i(-200, 20, 379),
    Vector3i(-200, 20, 380), Vector3i(-200, 20, 381), Vector3i(-200, 20, 382),
    Vector3i(-200, 20, 383), Vector3i(-200, 20, 384), Vector3i(-200, 20, 385),
    Vector3i(-200, 20, 386), Vector3i(-200, 20, 387), Vector3i(-200, 20, 388),
    Vector3i(-200, 20, 389), Vector3i(-200, 20, 390), Vector3i(-200, 20, 391),
    Vector3i(-200, 19, 392), Vector3i(-200, 19, 393), Vector3i(-200, 19, 394),
    Vector3i(-200, 19, 395), Vector3i(-200, 19, 396), Vector3i(-200, 19, 397),
    Vector3i(-200, 19, 398), Vector3i(-200, 19, 399), Vector3i(-200, 19, 400),
    Vector3i(-200, 19, 401), Vector3i(-201, 20, 401), Vector3i(-201, 20, 402),
    Vector3i(-201, 20, 403), Vector3i(-201, 20, 404), Vector3i(-201, 20, 405),
    Vector3i(-201, 19, 406), Vector3i(-201, 19, 407), Vector3i(-201, 18, 408),
    Vector3i(-202, 19, 408), Vector3i(-202, 19, 409), Vector3i(-202, 19, 410),
    Vector3i(-202, 19, 411), Vector3i(-202, 18, 412), Vector3i(-202, 18, 413),
    Vector3i(-203, 19, 413), Vector3i(-203, 19, 414), Vector3i(-203, 19, 415),
    Vector3i(-203, 19, 416), Vector3i(-203, 19, 417), Vector3i(-204, 20, 417),
    Vector3i(-204, 20, 418), Vector3i(-204, 19, 419), Vector3i(-204, 19, 420),
    Vector3i(-205, 20, 420), Vector3i(-205, 20, 421), Vector3i(-205, 19, 422),
    Vector3i(-205, 19, 423), Vector3i(-206, 20, 423), Vector3i(-206, 20, 424),
    Vector3i(-206, 19, 425), Vector3i(-207, 20, 425), Vector3i(-207, 20, 426),
    Vector3i(-208, 21, 426), Vector3i(-208, 20, 427), Vector3i(-208, 19, 428),
    Vector3i(-208, 18, 429), Vector3i(-208, 17, 430), Vector3i(-208, 17, 431),
    Vector3i(-208, 17, 432), Vector3i(-208, 16, 433), Vector3i(-208, 16, 434),
    Vector3i(-208, 16, 435), Vector3i(-208, 15, 436), Vector3i(-208, 15, 437),
    Vector3i(-208, 15, 438),
]


const _GROTTO_TO_RUST: Array[Vector3i] = [
    Vector3i(-208, 15, 438), Vector3i(-208, 15, 439), Vector3i(-208, 15, 440),
    Vector3i(-208, 15, 441), Vector3i(-208, 15, 442), Vector3i(-208, 15, 443),
    Vector3i(-208, 15, 444), Vector3i(-208, 15, 445), Vector3i(-208, 15, 446),
    Vector3i(-208, 15, 447), Vector3i(-208, 15, 448), Vector3i(-209, 15, 448),
    Vector3i(-209, 15, 449), Vector3i(-210, 15, 449), Vector3i(-211, 15, 449),
    Vector3i(-212, 15, 449), Vector3i(-213, 15, 449), Vector3i(-214, 15, 449),
    Vector3i(-215, 15, 449), Vector3i(-215, 16, 450), Vector3i(-215, 16, 451),
    Vector3i(-215, 16, 452), Vector3i(-215, 17, 453), Vector3i(-215, 17, 454),
    Vector3i(-215, 18, 455), Vector3i(-215, 19, 456), Vector3i(-215, 20, 457),
    Vector3i(-215, 21, 458), Vector3i(-215, 22, 459), Vector3i(-215, 22, 460),
    Vector3i(-215, 22, 461), Vector3i(-215, 22, 462), Vector3i(-215, 22, 463),
    Vector3i(-215, 22, 464), Vector3i(-215, 22, 465), Vector3i(-215, 22, 466),
    Vector3i(-215, 22, 467), Vector3i(-215, 22, 468), Vector3i(-215, 22, 469),
    Vector3i(-215, 22, 470), Vector3i(-215, 22, 471), Vector3i(-215, 22, 472),
    Vector3i(-215, 22, 473), Vector3i(-215, 22, 474), Vector3i(-215, 22, 475),
    Vector3i(-215, 22, 476), Vector3i(-215, 21, 477), Vector3i(-215, 21, 478),
    Vector3i(-215, 21, 479), Vector3i(-215, 21, 480), Vector3i(-215, 21, 481),
    Vector3i(-215, 21, 482), Vector3i(-215, 21, 483), Vector3i(-215, 21, 484),
    Vector3i(-215, 21, 485), Vector3i(-215, 20, 486), Vector3i(-215, 20, 487),
    Vector3i(-215, 20, 488), Vector3i(-215, 20, 489), Vector3i(-215, 20, 490),
    Vector3i(-215, 20, 491), Vector3i(-215, 19, 492), Vector3i(-215, 19, 493),
    Vector3i(-214, 19, 493), Vector3i(-214, 19, 494), Vector3i(-214, 19, 495),
    Vector3i(-213, 19, 495), Vector3i(-213, 19, 496), Vector3i(-213, 19, 497),
    Vector3i(-213, 19, 498), Vector3i(-212, 18, 498), Vector3i(-212, 18, 499),
    Vector3i(-211, 18, 499), Vector3i(-211, 18, 500), Vector3i(-210, 18, 500),
    Vector3i(-210, 18, 501), Vector3i(-210, 18, 502), Vector3i(-210, 18, 503),
    Vector3i(-210, 18, 504), Vector3i(-209, 17, 504), Vector3i(-208, 17, 504),
    Vector3i(-208, 17, 505), Vector3i(-208, 17, 506), Vector3i(-207, 17, 506),
    Vector3i(-207, 17, 507), Vector3i(-207, 17, 508), Vector3i(-207, 17, 509),
    Vector3i(-206, 16, 509), Vector3i(-206, 16, 510), Vector3i(-205, 16, 510),
    Vector3i(-205, 16, 511), Vector3i(-204, 16, 511), Vector3i(-204, 16, 512),
    Vector3i(-204, 16, 513), Vector3i(-204, 16, 514), Vector3i(-204, 16, 515),
    Vector3i(-203, 15, 515), Vector3i(-202, 15, 515), Vector3i(-202, 15, 516),
    Vector3i(-202, 15, 517), Vector3i(-201, 15, 517), Vector3i(-201, 15, 518),
    Vector3i(-201, 14, 519), Vector3i(-200, 14, 519), Vector3i(-200, 14, 520),
    Vector3i(-200, 14, 521), Vector3i(-200, 14, 522), Vector3i(-199, 14, 522),
    Vector3i(-199, 14, 523), Vector3i(-199, 14, 524), Vector3i(-199, 14, 525),
    Vector3i(-199, 14, 526), Vector3i(-198, 13, 526), Vector3i(-198, 13, 527),
    Vector3i(-197, 13, 527), Vector3i(-197, 13, 528), Vector3i(-197, 13, 529),
    Vector3i(-197, 13, 530), Vector3i(-197, 13, 531), Vector3i(-197, 13, 532),
    Vector3i(-197, 13, 533), Vector3i(-196, 12, 533), Vector3i(-196, 12, 534),
    Vector3i(-195, 12, 534), Vector3i(-195, 12, 535), Vector3i(-195, 12, 536),
    Vector3i(-195, 12, 537), Vector3i(-195, 12, 538), Vector3i(-195, 13, 539),
    Vector3i(-195, 12, 540), Vector3i(-195, 12, 541), Vector3i(-195, 12, 542),
    Vector3i(-195, 12, 543), Vector3i(-195, 12, 544), Vector3i(-195, 12, 545),
    Vector3i(-195, 12, 546), Vector3i(-195, 12, 547), Vector3i(-195, 12, 548),
    Vector3i(-195, 12, 549), Vector3i(-195, 12, 550), Vector3i(-195, 12, 551),
    Vector3i(-195, 12, 552), Vector3i(-195, 12, 553), Vector3i(-195, 12, 554),
    Vector3i(-195, 12, 555), Vector3i(-195, 12, 556), Vector3i(-195, 12, 557),
    Vector3i(-195, 11, 558), Vector3i(-195, 11, 559), Vector3i(-195, 11, 560),
    Vector3i(-195, 11, 561), Vector3i(-195, 11, 562), Vector3i(-195, 11, 563),
    Vector3i(-195, 11, 564), Vector3i(-195, 11, 565), Vector3i(-195, 10, 566),
    Vector3i(-195, 10, 567), Vector3i(-195, 10, 568),
]


const _RUST_TO_WALL: Array[Vector3i] = [
    Vector3i(-195, 10, 568), Vector3i(-194, 10, 568), Vector3i(-193, 10, 568),
    Vector3i(-193, 9, 569), Vector3i(-193, 9, 570), Vector3i(-193, 9, 571),
    Vector3i(-193, 9, 572), Vector3i(-193, 9, 573), Vector3i(-193, 9, 574),
    Vector3i(-193, 9, 575), Vector3i(-193, 9, 576), Vector3i(-193, 9, 577),
    Vector3i(-193, 9, 578), Vector3i(-193, 9, 579), Vector3i(-193, 10, 580),
    Vector3i(-193, 10, 581), Vector3i(-193, 11, 582),
]
