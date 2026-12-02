# art_source

VARCO 원본(.glb, 컨셉 .png)과 폴리싱용 .blend를 두는 곳. 게임 빌드에는 들어가지 않는다(`.gdignore`).
대용량이라 Git LFS로 관리한다(`.gitattributes`). 각자 컴퓨터에서 `git lfs install` 후 커밋한다.

## M0 시범 에셋 원본

VARCO 흐름 `36eeaa83-211b-4fba-a8ad-e547e2cdb697`(Untitled)의 캔버스 y≈80000 구역에 노드가 모여 있다.
아래 링크로 같은 파일을 다시 받을 수 있다.

| 파일 | 내용 | 링크 |
| --- | --- | --- |
| `varco/crop_turnip_concept.png` | 순무 컨셉 | https://3d.varco.ai/api/objects/c58d017655e0e1abfa1a6f9ec554451a.png |
| `varco/crop_turnip_raw.glb` | 하이폴리 10만 | https://3d.varco.ai/api/objects/c03049fe6286b5becb11a401079c7f89.glb |
| `varco/prop_fence_wood_concept.png` | 울타리 컨셉 | https://3d.varco.ai/api/objects/204f0abf7695982292635941c7a9f6d7.png |
| `varco/prop_fence_wood_raw.glb` | 하이폴리 10만 | https://3d.varco.ai/api/objects/64a647229dc6b3a34fdebfddf15f0b6e.glb |
| `varco/prop_fence_wood_remesh.glb` | 쿼드 리메시 | https://3d.varco.ai/api/objects/cc6e73ff905dfaae0f55e140c6980f01.glb |
| `varco/char_player_concept.png` | 플레이어 컨셉 | https://3d.varco.ai/api/objects/a5a32a085f6a30c82e3759c8da3ec29e.png |
| `varco/char_player_raw.glb` | 하이폴리 20만, T포즈 | https://3d.varco.ai/api/objects/644852cd472255ebb075efd2d2f438ba.glb |
| `varco/char_player_remesh.glb` | 쿼드 리메시 | https://3d.varco.ai/api/objects/cc6684799762c09ef4c26defaf4e059a.glb |
| `varco/char_player_rig_walk.glb` | 자동 리깅 + 걷기 | https://3d.varco.ai/api/objects/3cba8c11c434c3d714f9dd2ac6d265b7.glb |
| `varco/char_player_rig_idle.glb` | 자동 리깅 + 대기 | https://3d.varco.ai/api/objects/265972d6d75366a82597cef909845b17.glb |

`blend/*.blend`와 `varco/char_player_low.glb`는 위 원본으로 `docs/asset-pipeline.md`의 명령을 돌리면 다시 만들어진다.

## M2 에셋 원본

같은 흐름의 y≈83000~91400 구역. 3D 원본(`varco/<이름>_raw.glb`) 링크:

| 이름 | 링크 |
| --- | --- |
| crop_carrot | https://3d.varco.ai/api/objects/df703c4999b3f9b16ad8a18daea556c5.glb |
| crop_potato | https://3d.varco.ai/api/objects/b0210d39b3a59d4aae410d32e91e10bb.glb |
| crop_sprout | https://3d.varco.ai/api/objects/5dd23a2643650af1526ad77624c912f1.glb |
| crop_young | https://3d.varco.ai/api/objects/51b17d7249e17aa3b11503b61c482b95.glb |
| bld_farmhouse | https://3d.varco.ai/api/objects/4ae3fc1c053a506c505a06cd5e5636f5.glb |
| prop_shipping_bin | https://3d.varco.ai/api/objects/a5b334f96922a8d9266ee18a9fecd02f.glb |
| prop_seed_stand | https://3d.varco.ai/api/objects/749ba48425cf517a7b61a8d67dfade2c.glb |
| tree_oak | https://3d.varco.ai/api/objects/6bf6474e312517831380ac320c630a91.glb |
| rock_stone | https://3d.varco.ai/api/objects/3335ee3fc6bbabb5aead59dd6ac7743a.glb |
| prop_twig | https://3d.varco.ai/api/objects/2d2c601a42f8aa0a31edf1d74bf97d13.glb |
| prop_weed | https://3d.varco.ai/api/objects/408f573194399d1914467c60cab8c3a4.glb |
| tool_hoe | https://3d.varco.ai/api/objects/995a72a5f423ba8f344542eb18d7147e.glb |
| tool_watering_can | https://3d.varco.ai/api/objects/4385b413c7bec6b5677e3d032f8e6531.glb |
| tool_axe | https://3d.varco.ai/api/objects/219272c4e6c57cb7b941de3aa31c84da.glb |
| tool_pickaxe | https://3d.varco.ai/api/objects/b246674c7c40f3931e866b93bebe79a7.glb |
| char_player_rig_pickup | https://3d.varco.ai/api/objects/da67c08aa94a613e71601689016eac61.glb |
| char_player_rig_hammer (미사용) | https://3d.varco.ai/api/objects/3f8e5661ecf30130881b3c4da1c729c2.glb |
