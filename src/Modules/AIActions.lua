-- Controlled native PoB editing; no model-provided Lua is executed.
local M = {}
local function clean(v) return tostring(v or ""):gsub("[\r\n\t]", " ") end
local function integer(v, lo, hi)
	local n = tonumber(v)
	assert(n and n == math.floor(n) and n >= lo and n <= hi, "Invalid integer: "..tostring(v))
	return n
end
local statKeys = {"Life","EnergyShield","Mana","ManaUnreserved","FullDPS","CombinedDPS","TotalDPS","TotalEHP","PhysicalMaximumHitTaken","FireMaximumHitTaken","ColdMaximumHitTaken","LightningMaximumHitTaken","ChaosMaximumHitTaken","FireResist","ColdResist","LightningResist","ChaosResist","Str","Dex","Int","LifeRegen","ManaRegen"}
function M.Stats(build)
	local rows = {}
	local output = build.calcsTab.mainOutput or {}
	for _, key in ipairs(statKeys) do
		local n = output[key]
		if type(n) == "number" and n == n then
			table.insert(rows, key..": "..tostring(n))
		end
	end
	local minion = output.Minion
	if type(minion) == "table" then
		for _, key in ipairs({"CombinedDPS","TotalDPS","Life"}) do
			if type(minion[key]) == "number" then table.insert(rows, "Minion "..key..": "..tostring(minion[key])) end
		end
	end
	return table.concat(rows, "\n")
end
function M.Context(build)
	local spec, rows = build.spec, {}
	local function add(s) table.insert(rows,s) end
	add("Class: "..clean(spec.curClassName).." | Ascendancy: "..clean(spec.curAscendClassName).." | Level: "..build.characterLevel)
	local used, asc = spec:CountAllocNodes()
	add("Allocated: "..used.." passive, "..asc.." ascendancy. Tree version: "..clean(spec.treeVersion))
	add("Main skill group: "..tostring(build.mainSocketGroup))
	add(M.Stats(build))
	for i, group in ipairs(build.skillsTab.socketGroupList) do
		local gems = {}
		for _, gem in ipairs(group.gemList) do
			table.insert(gems, clean(gem.gemId).." "..clean(gem.nameSpec).." L"..clean(gem.level).." Q"..clean(gem.quality))
		end
		add("Group "..i.." "..clean(group.label).." ["..clean(group.slot).."]: "..table.concat(gems, ", "))
	end
	for id, node in pairs(spec.allocNodes) do add("Allocated node "..id..": "..clean(node.name)) end
	for name, slot in pairs(build.itemsTab.slots) do
		local item = build.itemsTab.items[slot.selItemId]
		if item then add("Equipped "..name..":\n"..tostring(item.raw or item.name)) end
	end
	for k,v in pairs(build.configTab.input or {}) do
		if type(v) == "boolean" or type(v) == "number" or type(v) == "string" then
			add("Config "..clean(k)..": "..clean(v))
		end
	end
	return table.concat(rows,"\n")
end
function M.Catalog(build)
	local rows = {}
	local function add(...) local a={...}; for i,v in ipairs(a) do a[i]=clean(v) end; table.insert(rows,table.concat(a,"\t")) end
	for id, class in pairs(build.spec.tree.classes) do
		add("class",id,class.name)
		for aid, ascend in pairs(class.classes or {}) do add("class",aid,class.name,ascend.name) end
	end
	for id, node in pairs(build.spec.nodes) do
		if node.name and node.type ~= "Mastery" and node.type ~= "ClassStart" and node.type ~= "AscendClassStart" then
			add("node",id,node.name,node.type,node.ascendancyName or "",table.concat(node.sd or {}, "; "))
		end
	end
	for id, gem in pairs(build.data.gems) do
		if gem.grantedEffect and not gem.grantedEffect.unsupported then
			add("gem",id,gem.name,gem.grantedEffect.support and "support" or "active")
		end
	end
	for name, slot in pairs(build.itemsTab.slots) do
		if not slot.nodeId then add("slot",name) end
	end
	table.sort(rows)
	return table.concat(rows,"\n")
end
local function findByName(list, name)
	for id, value in pairs(list) do
		if value.name and value.name:lower() == name:lower() then return id end
	end
	error("Unknown class or ascendancy: "..name)
end
local function groupIndex(skills, value)
	return integer(value,1,#skills.socketGroupList)
end
local function getSlot(items,name)
	local slot = items.slots[name]
	assert(slot and not slot.nodeId and not slot.inactive, "Unsupported or inactive slot: "..name)
	return slot
end
local function applyOne(build,a)
	local spec, skills, items = build.spec,build.skillsTab,build.itemsTab
	local op = a[1]
	if op == "level" then
		build.characterLevel = integer(a[2],1,100)
		build.characterLevelAutoMode = false
		build.controls.characterLevel:SetText(build.characterLevel)
		build.controls.levelScalingButton.label = "Manual"
	elseif op == "class" then
		local id = findByName(spec.tree.classes,a[2])
		if id ~= spec.curClassId then
			assert(spec:CountAllocNodes() == 0, "Reset the passive tree explicitly before changing class")
			spec:SelectClass(id)
		end
	elseif op == "ascendancy" then
		spec:SelectAscendClass(findByName(spec.curClass.classes,a[2]))
	elseif op == "reset_tree" then
		spec:ResetNodes()
		spec:BuildAllDependsAndPaths()
	elseif op == "allocate" or op == "deallocate" then
		local node = spec.nodes[integer(a[2],1,2147483647)]
		assert(node and node.type ~= "Mastery" and node.type ~= "ClassStart" and node.type ~= "AscendClassStart","Invalid or unsupported passive")
		if op == "allocate" and not node.alloc then
			assert(node.path,"Passive cannot be reached from selected class")
			for _, pathNode in ipairs(node.path) do assert(pathNode.type ~= "Mastery","Path requires manual mastery selection") end
			spec:AllocNode(node)
			assert(node.alloc,"PoB did not allocate the requested node")
		elseif op == "deallocate" and node.alloc then
			spec:DeallocNode(node)
		end
	elseif op == "skill_group" then
		local idx = integer(a[2],0,#skills.socketGroupList)
		if idx > 0 then assert(not skills.socketGroupList[idx].source,"Cannot replace an item-granted group") end
		local group = {enabled=true,includeInFullDPS=false,label=a[3]:sub(1,120),mainActiveSkill=1,mainActiveSkillCalcs=1,gemList={}}
		local seen = {}
		for id in a[4]:gmatch("[^,]+") do
			id = id:match("^%s*(.-)%s*$")
			local gem = build.data.gems[id]
			assert(gem and gem.grantedEffect and not gem.grantedEffect.unsupported,"Unknown or unsupported gem: "..id)
			assert(not seen[id],"Duplicate gem: "..id)
			seen[id]=true
			assert((#group.gemList == 0 and not gem.grantedEffect.support) or (#group.gemList > 0 and gem.grantedEffect.support),"First gem must be active, remaining gems supports")
			table.insert(group.gemList,{gemId=id,nameSpec=gem.name,level=gem.naturalMaxLevel or 20,quality=0,enabled=true,enableGlobal1=true,enableGlobal2=false,count=1})
			assert(#group.gemList <= 6,"Maximum six gems per group")
		end
		assert(#group.gemList > 0,"Empty skill group")
		skills:ProcessSocketGroup(group)
		for _, gem in ipairs(group.gemList) do assert(gem.gemData and not gem.errMsg,"PoB rejected gem") end
		if idx == 0 then table.insert(skills.socketGroupList,group) else skills.socketGroupList[idx]=group end
	elseif op == "remove_group" then
		local idx=groupIndex(skills,a[2])
		assert(not skills.socketGroupList[idx].source,"Cannot remove an item-granted group")
		table.remove(skills.socketGroupList,idx)
		build.mainSocketGroup=1
	elseif op == "main_group" then
		build.mainSocketGroup=groupIndex(skills,a[2])
		skills.socketGroupList[build.mainSocketGroup].includeInFullDPS=true
	elseif op == "equip" then
		local slot=getSlot(items,a[2])
		local raw=a[3]
		assert(#raw <= 12000 and raw:match("^Rarity: "), "Expected PoB item text")
		local item=new("Item"):Item(raw)
		assert(item.base and items:IsItemValidForSlot(item,a[2]),"Invalid item base or slot")
		items:AddItem(item,true)
		slot:SetSelItemId(item.id)
	elseif op == "unequip" then
		getSlot(items,a[2]):SetSelItemId(0)
	elseif op == "notes" then
		local edit=build.notesTab.controls.edit
		edit:SetText(edit.buf.."\n\nAI notes:\n"..a[2])
	else
		error("Unsupported action: "..tostring(op))
	end
end
function M.Apply(build,actions)
	assert(#actions > 0 and #actions <= 160,"Invalid plan length")
	for i,a in ipairs(actions) do
		local ok,err=pcall(applyOne,build,a)
		if not ok then error("Action "..i.." ("..tostring(a[1]).."): "..tostring(err)) end
	end
	local used,asc,secondary=build.spec:CountAllocNodes()
	assert(used <= math.min(122,build.characterLevel-1+23),"Passive point cap exceeded (conservative endgame cap)")
	assert(asc <= 8 and secondary <= 8,"Ascendancy point cap exceeded")
	for name, slot in pairs(build.itemsTab.slots) do
		local item=build.itemsTab.items[slot.selItemId]
		if item and not slot.nodeId then assert(build.itemsTab:IsItemValidForSlot(item,name),"Incompatible equipment: "..name) end
	end
	build.mainSocketGroup=math.max(1,math.min(build.mainSocketGroup or 1,#build.skillsTab.socketGroupList))
	build.skillsTab:SetDisplayGroup(nil)
	build.skillsTab:RebuildImbuedSupportBySlot()
	build.itemsTab:PopulateSlots()
	build.configTab:BuildModList()
	build.spec:SetWindowTitleWithBuildClass()
	build.spec:AddUndoState()
	build.skillsTab:AddUndoState()
	build.itemsTab:AddUndoState()
	build.modFlag=true
	build.buildFlag=true
end
return M
