extends RefCounted

# The four presentation styles can be shared by any number of prizes.
const RARITY := ["SP","UR","SSR","SR"]
const NAMES := ["宇宙重生","黄金降临","虚空觉醒","星光凝聚"]
const FANREN_NAMES := ["青竹蜂云剑阵","金丹凝聚","紫气东来","灵气初现"]

static func effect_name(rank:int,fanren:bool) -> String:
	return FANREN_NAMES[rank] if fanren else NAMES[rank]

const METALS := ["ffcd75","ffe091","dfacff","97eaff"]
const BASES := ["ff3318","f99912","981aff","128eff"]
const INTRO := [4.35,1.64,1.16,1.10]
const REVEAL := [4.25,3.36,2.34,1.80]
const WINGS := [3,1,0,0]
const SLOW := [.034,.09,.47,.72]
const HEARTBEATS := [3.17,3.86]
const BRAKE := .48
const FLIP := 1.60
const FINISH := 2.28

static func tier(spec:Dictionary,index:int) -> int:
	# Original saves used the prize index as the presentation style.
	return spec.get("tier",mini(index,RARITY.size()-1))
