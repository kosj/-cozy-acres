class_name BodyPoseModifier
extends SkeletonModifier3D
## 도구를 쓸 때 몸통을 움직이는 모디파이어: 엉덩이를 낮추고(무릎 굽힘), 허리를 숙이거나 젖히고, 어깨를 돌린다.
## 걷기·대기 동작 위에 얹는다. 다리는 뒤에 오는 TwoBoneIK3D 가 발을 땅에 붙여 둔다.
## 값의 기준 공간은 캐릭터 공간(Visual: +Z 앞, +Y 위, +X 캐릭터 왼쪽)이다.

## 엉덩이를 낮추는 거리(m)
var crouch := 0.0
## 허리 앞으로 숙이기(도, 음수면 뒤로 젖힘). 척추 세 마디에 나눠 준다.
var lean := 0.0
## 어깨 돌리기(도, 양수면 캐릭터 왼쪽으로)
var twist := 0.0
## 캐릭터 공간 → 스켈레톤 공간. ToolRig 가 정해 준다.
var visual_to_skeleton := Transform3D.IDENTITY

const SPINE := ["Spine", "Spine1", "Spine2"]


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var w := influence
	var basis := visual_to_skeleton.basis
	var hips := sk.find_bone("Hips")
	if hips >= 0 and crouch != 0.0:
		var g := sk.get_bone_global_pose(hips)
		g.origin -= basis * Vector3.UP * crouch * w
		sk.set_bone_global_pose(hips, g)
	if lean == 0.0 and twist == 0.0:
		return
	var side := (basis * Vector3.RIGHT).normalized()
	var up := (basis * Vector3.UP).normalized()
	var per_lean := deg_to_rad(lean) * w / SPINE.size()
	var per_twist := deg_to_rad(twist) * w / SPINE.size()
	for name: String in SPINE:
		var b := sk.find_bone(name)
		if b < 0:
			continue
		var g := sk.get_bone_global_pose(b)
		var r := Basis(up, per_twist) * Basis(side, per_lean)
		g.basis = r * g.basis
		sk.set_bone_global_pose(b, g)
