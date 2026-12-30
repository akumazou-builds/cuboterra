# Trabalhar no Cuboterra

1. Leia PROJECT_STATE.md, KNOWN_ISSUES.md e ROADMAP.md antes de alterar código. Confira a revisão atual de main e preserve trabalho alheio. Use branch para alterações grandes e commits descritivos. Não publique saves ou caches.
2. Prefira português brasileiro na interface e nos relatos. Preserve a atmosfera confortável, silhuetas voxel distintas, pixel art original de 32 px e legibilidade nas duas câmeras. Referências visuais não autorizam copiar assets. Preserve créditos.
3. Mantenha IDs estáveis e compatibilidade dos mundos. Para cada item novo, registre ID, definição, textura, nome, uso, obtenção e receita quando aplicável. Confira a paleta automática e teste o uso no jogo antes de fechar toda build. Distinga estados internos de itens obtíveis.
4. Calcule atributos no nascimento ou na ação relevante. Prefira sinais, filas limitadas e temporizadores pontuais. Não introduza varreduras periódicas globais. Preserve a separação entre simulação próxima e horizonte em RAM. Meça antes de mudar meshing, streaming ou física.
5. Use Godot Standard 4.8, GDScript com quatro espaços e preload explícito. Não edite à mão os dados gerados do atlas. Revise mudanças do gerador e as licenças dos sons.
6. Siga CHECKLIST_DE_BUILD.md. Atualize os seis documentos quando houver mudança relevante. Registre ambiente, falhas e lacunas. Distingua inspeção, simulação automatizada e teste humano. Não declare Windows, áudio audível ou FPS validados com base em headless.
7. Preserve o campo opcional cargo nas entidades de tipo 5. Confira mochila e alforjes juntos com E e rode check_ai_audio.gd ao mudar IA, sons, controles ou montarias.
8. A cada atualização do site, entregue também a versão iPhone. Preserve uma única aplicação responsiva em web/src. Compile index.html e iphone.html juntos e confira que os dois têm os mesmos bytes. Teste o teclado e o toque em retrato e paisagem. Diferencie emulação WebKit de Safari em aparelho físico.
