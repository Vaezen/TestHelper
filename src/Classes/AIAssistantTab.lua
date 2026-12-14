-- Native PoB AI Assistant tab. The backend only communicates through a private
-- per-launch directory; no remote listener and no AI-generated code execution.
local Actions = require("Modules.AIActions")
local AI = newClass("AIAssistantTab","ControlHost","Control")
local sequence = 0
local restoredMessage
local function read(path)
	local file = io.open(path,"rb")
	if not file then return nil end
	local value = file:read(12000001)
	file:close()
	if value and #value <= 12000000 then return value end
end
local function write(path, value)
	local file,err = io.open(path..".tmp","wb")
	assert(file,err)
	local ok,msg=file:write(value)
	file:close()
	assert(ok,msg)
	local moved,why=os.rename(path..".tmp",path)
	assert(moved,why)
end
local function encode(v) return common.base64.encode(tostring(v or "")) end
local function decode(v) return common.base64.decode(v) end
local modes={"Advisor","Editor","Architect"}
local arity={level=1,class=1,ascendancy=1,reset_tree=0,allocate=1,deallocate=1,skill_group=3,remove_group=1,equip=2,unequip=1,main_group=1,notes=1}

function AI:AIAssistantTab(build)
	self:ControlHost()
	self:Control()
	self.build=build
	self.folder=os.getenv("POB_AI_BRIDGE")
	self.mode="Advisor"
	self.status="Start with the AI Edition launcher to connect the backend."
	self.controls.heading=new("LabelControl"):LabelControl({"TOPLEFT",self,"TOPLEFT"},{12,10,0,20},"^xD5B47C AI BUILD ARCHITECT")
	self.controls.updateAI=new("ButtonControl"):ButtonControl({"TOPRIGHT",self,"TOPRIGHT"},{-12,10,122,24},"Update AI",function()
		local ok,err=pcall(function()
			if not read(self.folder.."/update-request") then write(self.folder.."/update-request","check") end
		end)
		if not ok then self:SetReply("Update request failed: "..tostring(err)) end
	end)
	self.controls.updateAI.enabled=function() return self.folder and os.getenv("POB_AI_VERSION") and not self.pending end
	self.controls.updateAI.tooltipText="Check GitHub for AI Edition releases. Saved builds and settings are preserved."
	self.controls.mode=new("DropDownControl"):DropDownControl({"TOPLEFT",self,"TOPLEFT"},{12,42,140,22},modes,function(index)
		self.mode=modes[index]
		self.plan=nil
	end)
	self.controls.mode:SetSel(1)
	self.controls.mode.enabled=function() return not self.pending end
	self.controls.status=new("LabelControl"):LabelControl({"TOPLEFT",self,"TOPLEFT"},{164,45,0,16},function() return self.status end)
	self.controls.hint=new("LabelControl"):LabelControl({"TOPLEFT",self,"TOPLEFT"},{12,72,0,14},"^8Advisor: read only | Editor: revise build | Architect: create a build")
	self.controls.prompt=new("EditControl"):EditControl({"TOPLEFT",self,"TOPLEFT"},{12,94,0,90},"","Ask about your build, or describe the build to create...","^%C\t\n",12000,nil,16,true)
	self.controls.prompt.width=function() return math.max(100,self.width-24) end
	self.controls.send=new("ButtonControl"):ButtonControl({"TOPLEFT",self,"TOPLEFT"},{12,194,90,24},"Send",function()
		local ok,err=pcall(self.Send,self)
		if not ok then self.status="^1Request failed"; self:SetReply(tostring(err)) end
	end)
	self.controls.send.enabled=function() return not self.pending and self.folder and self.controls.prompt.buf:match("%S") end
	self.controls.apply=new("ButtonControl"):ButtonControl({"LEFT",self.controls.send,"RIGHT"},{8,0,124,24},"Apply plan",function() self:Apply() end)
	self.controls.apply.enabled=function() return self.plan and not self.pending and #self.plan>0 end
	self.controls.undo=new("ButtonControl"):ButtonControl({"LEFT",self.controls.apply,"RIGHT"},{8,0,105,24},"Undo AI edit",function()
		main:OpenConfirmPopup("Restore pre-AI snapshot","This restores the snapshot as an unsaved draft. Changes after the AI edit will not be retained in that draft.","Restore",function()
			self:Restore(self.undoXML,"Restored pre-AI snapshot.")
		end)
	end)
	self.controls.undo.enabled=function() return self.undoXML and not self.pending end
	self.controls.clear=new("ButtonControl"):ButtonControl({"LEFT",self.controls.undo,"RIGHT"},{8,0,70,24},"Clear",function()
		self.plan=nil
		self.controls.prompt:SetText("")
		self:SetReply("")
	end)
	self.controls.clear.enabled=function() return not self.pending end
	self.controls.result=new("EditControl"):EditControl({"TOPLEFT",self,"TOPLEFT"},{12,230,0,0},"",nil,"^%C\t\n",nil,nil,16,true)
	self.controls.result.width=function() return math.max(100,self.width-24) end
	self.controls.result.height=function() return math.max(80,self.height-242) end
	if restoredMessage then build.viewMode="AI" end
	self:SetReply(restoredMessage or "Welcome to AI Edition.\n\nStart the backend using PoB AI Edition.exe. /status reads the live build without an API key. Select Editor and try /level 90 to test the preview/apply/undo workflow.\n\nFor an entire new character, start an empty PoB build, select Architect and describe the gem, class, content, budget and defense goals. Review the plan before applying. Changes are not saved automatically.")
	restoredMessage=nil
	return self
end
function AI:SetReply(value)
	self.controls.result:SetText(tostring(value or ""):gsub("\r",""):gsub("%^",""))
end
function AI:Ready()
	if not self.folder then return false end
	local stamp=tonumber(read(self.folder.."/ready") or "")
	return stamp and math.abs(os.time()-stamp)<15
end
function AI:Send()
	assert(self:Ready(),"Backend not ready. Launch using PoB AI Edition.exe.")
	assert(not read(self.folder.."/request"),"Backend has a queued request")
	assert(not self.build.buildFlag,"PoB is recalculating; try again")
	local prompt=self.controls.prompt.buf
	assert(prompt:match("%S"),"Enter a request")
	self.plan=nil
	sequence=sequence+1
	local id=os.time().."-"..math.floor(GetTime()).."-"..sequence
	local snapshot=self.build:SaveDB("AI snapshot")
	assert(snapshot,"Cannot snapshot this build")
	local raw=table.concat({id,self.mode,encode(prompt),encode(Actions.Context(self.build)),encode(Actions.Catalog(self.build))},"\n").."\n"
	assert(#raw<12000000,"Build context is too large")
	os.remove(self.folder.."/response")
	write(self.folder.."/request",raw)
	self.pending={id=id,started=os.time(),revision=self.build.outputRevision,xml=snapshot,mode=self.mode}
	self.status="^xD5B47C Thinking / searching PoB data..."
	self:SetReply("Processing your request. The original build has not changed.")
end
function AI:Poll()
	if not self.pending then
		self.status=self.status or ""
		return
	end
	local raw=read(self.folder.."/response")
	if raw then
		local lines={}
		for line in (raw.."\n"):gmatch("([^\n]*)\n") do table.insert(lines,(line:gsub("\r$",""))) end
		if lines[1]==self.pending.id then
			os.remove(self.folder.."/response")
			local request=self.pending
			self.pending=nil
			local ok,err=pcall(function()
				local reply=decode(lines[3] or "")
				if lines[2]~="ok" then self.status="^1Backend error"; self:SetReply(reply); return end
				local plan={}
				local preview={}
				for i=4,#lines do
					if lines[i]~="" then
						local fields={}
						for part in (lines[i].."\t"):gmatch("([^\t]*)\t") do table.insert(fields,part) end
						local op=fields[1]
						assert(arity[op] and #fields==arity[op]+1,"Invalid backend action")
						for j=2,#fields do fields[j]=decode(fields[j]) end
						table.insert(plan,fields)
						table.insert(preview,#plan..". "..table.concat(fields," | "))
					end
				end
				assert(#plan<=160 and (request.mode~="Advisor" or #plan==0),"Invalid or read-only plan")
				self.plan=plan
				self.planRevision=request.revision
				self.planXML=request.xml
				self.status=#plan>0 and "^xD5B47C Review before applying" or "^2Response ready"
				self:SetReply(reply..(#plan>0 and "\n\n--- Proposed actions ("..#plan..") ---\n"..table.concat(preview,"\n") or ""))
			end)
			if not ok then self.plan=nil; self.status="^1Invalid backend response"; self:SetReply(err) end
			return
		end
	end
	if os.time()-self.pending.started>660 then
		self.pending=nil
		self.status="^1Request timed out"
		self:SetReply("The backend did not finish. Restart the launcher if needed.")
	end
end
function AI:Restore(xml,message)
	if not xml then return end
	restoredMessage=message
	-- The loaded build is a detached unsaved draft, never an overwrite.
	self.build.abortSave=true
	main:SetMode("BUILD",false,"AI restored draft",xml)
end
function AI:Apply()
	if not self.plan or #self.plan==0 then return end
	local build=self.build
	if build.buildFlag or build.outputRevision~=self.planRevision or build:SaveDB("AI snapshot")~=self.planXML then
		self.plan=nil
		self.status="^1Build changed"
		self:SetReply("The build changed since the request. Send it again to get a current plan.")
		return
	end
	local xml=self.planXML
	local before=Actions.Stats(build)
	local ok,err=pcall(Actions.Apply,build,self.plan)
	self.plan=nil
	if not ok then
		self:Restore(xml,"The proposed changes failed and were rolled back:\n"..tostring(err))
		return
	end
	self.undoXML=xml
	-- Detach from the original save path before the user can save the result.
	build.dbFileName=false
	build.dbFileSubPath=""
	if not build.buildName:match(" %(AI draft%)$") then build.buildName=build.buildName.." (AI draft)" end
	build.spec:SetWindowTitleWithBuildClass()
	self.beforeStats=before
	self.appliedRevision=build.outputRevision
	self.status="^2Applied to unsaved draft"
	self:SetReply("Applied. PoB is recalculating the build. Save As to retain this draft.")
end
function AI:Draw(viewPort,inputEvents)
	self.x,self.y,self.width,self.height=viewPort.x,viewPort.y,viewPort.width,viewPort.height
	if not self.pending and not self.plan and (self.status=="Start with the AI Edition launcher to connect the backend." or self.status=="^2Backend ready") then
		self.status=self:Ready() and "^2Backend ready" or "Start with the AI Edition launcher to connect the backend."
	end
	self:Poll()
	if self.appliedRevision and not self.build.buildFlag and self.build.outputRevision>self.appliedRevision then
		self.appliedRevision=nil
		self:SetReply("Changes applied to an unsaved draft.\n\n--- Before ---\n"..self.beforeStats.."\n\n--- After (native PoB calculation) ---\n"..Actions.Stats(self.build).."\n\nReview PoB warnings, gem compatibility, item legality and mana/attributes. The backend does not validate trade prices or every affix.\n\nAsk for another refinement or save the draft.")
	end
	self:ProcessControlsInput(inputEvents,viewPort)
	main:DrawBackground(viewPort)
	self:DrawControls(viewPort)
end
