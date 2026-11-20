return function(tools, tern, state, cx, fresh, selectedCase)
    local checks=0
    local function eq(actual,expected)
        assert(actual==expected,tostring(actual).." != "..tostring(expected))
        checks+=1
    end
    local function resolver()
        return {
            ready=function() return true end,
            check=function(_,nextCx,_,callback)
                callback(nextCx,{errors={},fallbacks={},paths={git="/usr/bin/git",lazygit="/usr/bin/lazygit"},pathEnv="/usr/bin"},nil)
            end,
        }
    end
    local function setup()
        state.panes={}
        state.addPane(1,{cwd="/work/project",tab=11})
        state.addPane(2,{cwd="/work/project",tab=11})
        state.tabs={{id=11,session=9}}
        state.layouts={[11]={tab=11,root={split="right",[1]={pane=1},[2]={pane=2}},floats={},focus=1}}
        state.focus=1
        state.currentSession=9
        state.nextPane=30
        state.nextPid=100
        state.nextToken=0
        state.samples=0
        state.processByPid={}
        state.processCallbacks={}
        state.pickChoices={}
        state.pickHandler=nil
        state.identityFiles={}
        state.directories={}
        state.existingPaths={["/bin/zsh"]=true}
        state.env={PATH="/usr/bin:/bin",SHELL="/bin/zsh"}
        state.loginPath=nil
        state.loginProbes=0
        state.shellProgram="/bin/zsh"
        state.timers={}
        state.kv={}
        state.splitLaunches={}
        state.commands={}
        state.events={}
        state.toasts={}
        state.deferProcess=false
        state.processInvalid=false
        state.splitMode=nil
        state.isGitRepo=true
        state.repoChecks=0
        tools.register({terminalKeybinding="ctrl+b>t",lazygitKeybinding="",endToolKeybinding=""},resolver(),nil)
        eq(state.commands.hide_tool==nil,true)
    end
    local function toolPanes()
        local found={}
        for _,pane in ipairs(cx.session:panes()) do
            if pane.pane>=30 then table.insert(found,pane) end
        end
        table.sort(found,function(a,b) return a.pane<b.pane end)
        return found
    end
    local function openScratch()
        state.commands.open_terminal.run(cx)
        return toolPanes()
    end
    local function chooseFirst(opts) return opts.items[1] end

    if selectedCase=="tool_size_config_rejects_invalid_ratios" then
        setup()
        tern.plugin.dir="/virtual/plugin"
        local configModule=fresh("config")
        local invalid={
            false,"",{}, {1}, {1,1,1}, {width=1,height=1},
            {0,1}, {1,0}, {-0.5,1}, {1,-0.5},
            {1.01,1}, {1,1.01}, {"1",1}, {1,false},
        }
        for _,key in ipairs({"lazygitSize","terminalSize"}) do
            for _,value in ipairs(invalid) do
                tern.fs.write(tern.plugin.dir.."/config.json",tern.json.encode({[key]=value}))
                local config,err=configModule.read()
                eq(type(err),"string")
                tools.register(config,resolver(),err)
                state.commands.open_terminal.run(cx)
                state.commands.open_lazygit.run(cx)
                eq(#toolPanes(),0)
                eq(state.toasts[#state.toasts].level,"error")
            end
        end

    elseif selectedCase=="same_tab_different_source_reuses" then
        setup()
        state.commands.open_terminal.run(cx)
        local first=toolPanes()
        eq(#first,1)
        local firstPane=first[1]
        eq(cx.session:focused(),firstPane.pane)
        eq(cx.session:pane(firstPane.pane).exited,nil)
        state.focus=2
        state.commands.open_terminal.run(cx)
        local after=toolPanes()
        eq(#after,1)
        eq(after[1].pane,firstPane.pane)
        eq(cx.session:focused(),firstPane.pane)
        eq(cx.session:pane(firstPane.pane).exited,nil)
        eq(cx.session:pane(firstPane.pane).floating,true)

    elseif selectedCase=="single_flight_same_key" then
        setup()
        state.deferProcess=true
        state.commands.open_terminal.run(cx)
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),0)
        state.deferProcess=false
        state.flushProcess()
        eq(#toolPanes(),1)
        eq(cx.session:focused(),toolPanes()[1].pane)

    elseif selectedCase=="stale_focus_aborts_creation" then
        setup()
        state.deferProcess=true
        state.commands.open_terminal.run(cx)
        state.focus=2
        state.deferProcess=false
        state.flushProcess()
        eq(#toolPanes(),0)
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].cwd,"/work/project")

    elseif selectedCase=="cwd_change_creates_distinct_instance" then
        setup()
        local first=openScratch()[1]
        state.focus=1
        state.panes[1].cwd="/work/other"
        state.commands.open_terminal.run(cx)
        local after=toolPanes()
        eq(#after,2)
        eq(after[1].cwd,"/work/project")
        eq(after[2].cwd,"/work/other")
        eq(after[1].pane,first.pane)

    elseif selectedCase=="tool_cd_keeps_origin_key" then
        setup()
        local first=openScratch()[1]
        state.panes[first.pane].cwd="/work/elsewhere"
        state.focus=1
        state.commands.open_terminal.run(cx)
        local after=toolPanes()
        eq(#after,1)
        eq(after[1].pane,first.pane)
        eq(after[1].cwd,"/work/elsewhere")

    elseif selectedCase=="different_tab_creates_distinct_instance" then
        setup()
        openScratch()
        state.tabs={{id=11,session=9},{id=12,session=9}}
        state.addPane(3,{cwd="/work/project",tab=12})
        state.layouts[12]={tab=12,root={pane=3},floats={},focus=3}
        state.focus=3
        state.commands.open_terminal.run(cx)
        local after=toolPanes()
        eq(#after,2)
        eq(after[1].cwd,"/work/project")
        eq(after[2].cwd,"/work/project")
        eq(after[1].tab,11)
        eq(after[2].tab,12)

    elseif selectedCase=="cross_tab_reuse_returns_origin_tab" then
        setup()
        local scratch=openScratch()[1]
        state.tabs={{id=11,session=9},{id=12,session=9}}
        state.addPane(3,{cwd="/work/project",tab=12})
        state.layouts[12]={tab=12,root={pane=3},floats={},focus=3}
        state.panes[scratch.pane].tab=12
        state.panes[scratch.pane].floating=false
        state.focus=1
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(cx.session:pane(scratch.pane).tab,11)
        eq(cx.session:pane(scratch.pane).floating,true)
        eq(cx.session:focused(),scratch.pane)

    elseif selectedCase=="tool_kinds_coexist" then
        setup()
        local scratch=openScratch()[1]
        state.focus=1
        state.commands.open_lazygit.run(cx)
        local after=toolPanes()
        eq(#after,2)
        eq(after[1].pane,scratch.pane)
        eq(after[1].floating,true)
        eq(after[2].floating,true)
        eq(cx.session:layout(11).floats[1].over,1)
        eq(cx.session:layout(11).floats[2].over,1)
        state.tick()
        cx.layout:park(after[2].pane)
        eq(cx.session:pane(after[2].pane).parked,true)
        state.pickHandler=chooseFirst
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(after[2].pane).parked,false)
        eq(cx.session:pane(after[2].pane).floating,true)
        eq(cx.session:focused(),after[2].pane)
        state.pickHandler=function(opts)
            for _,item in ipairs(opts.items) do if item.id=="end" then return item end end
            return nil
        end
        state.commands.end_tool.run(cx)
        eq(cx.session:pane(after[2].pane),nil)

    elseif selectedCase=="scratch_park_restore_and_end" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        eq(cx.session:pane(scratch.pane).parked,true)
        state.pickHandler=chooseFirst
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(cx.session:focused(),scratch.pane)
        eq(cx.session:pane(scratch.pane).floating,true)
        state.pickHandler=function(opts)
            for _,item in ipairs(opts.items) do if item.id=="end" then return item end end
            return nil
        end
        state.commands.end_tool.run(cx)
        eq(cx.session:pane(scratch.pane),nil)

    elseif selectedCase=="glance_pip_restore_and_end" then
        setup()
        local scratch=openScratch()[1]
        eq(cx.session:focused(),scratch.pane)
        -- Tern drops the PiP from focus to glance and returns focus to the owner.
        state.focus=1
        eq(cx.session:pane(scratch.pane).floating,true)
        eq(cx.session:pane(scratch.pane).parked==true,false)
        cx.layout:park(scratch.pane)
        eq(cx.session:pane(scratch.pane).parked,true)
        state.pickHandler=chooseFirst
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(cx.session:focused(),scratch.pane)
        state.focus=1
        state.pickHandler=function(opts)
            for _,item in ipairs(opts.items) do if item.id=="end" then return item end end
            return nil
        end
        state.commands.end_tool.run(cx)
        eq(cx.session:pane(scratch.pane),nil)

    elseif selectedCase=="bar_restore_managed_tool_returns_origin_tab" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.tabs={{id=11,session=9},{id=12,session=9}}
        state.addPane(3,{cwd="/work/project",tab=12})
        state.layouts[12]={tab=12,root={pane=3},floats={},focus=3}
        state.focus=3
        local nextPaneBefore=state.nextPane
        local status,reason=tools.restoreSelected(cx,scratch.pane)
        eq(status,"restored")
        eq(reason,nil)
        eq(cx.session:pane(scratch.pane).tab,11)
        eq(cx.session:pane(scratch.pane).floating,true)
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(state.nextPane,nextPaneBefore)
        eq(state.samples,0)
        eq(cx.session:pane(1)~=nil,true)
        eq(cx.session:pane(2)~=nil,true)

    elseif selectedCase=="bar_restore_orphan_reassigns_tab" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.tabs={{id=12,session=9}}
        state.panes[1].tab=12
        state.panes[2].tab=12
        state.layouts[12]={tab=12,root={split="right",[1]={pane=1},[2]={pane=2}},floats={},focus=1}
        state.focus=1
        local nextPaneBefore=state.nextPane
        local status,reason=tools.restoreSelected(cx,scratch.pane)
        eq(status,"restored")
        eq(reason,nil)
        eq(cx.session:pane(scratch.pane).tab,12)
        eq(cx.session:pane(scratch.pane).floating,true)
        eq(cx.session:focused(),scratch.pane)
        eq(state.nextPane,nextPaneBefore)
        state.focus=2
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].pane,scratch.pane)
        eq(cx.session:pane(1).parked==true,false)
        eq(cx.session:pane(2).parked==true,false)

    elseif selectedCase=="bar_restore_conflict_stops_without_switching" then
        setup()
        local original=openScratch()[1]
        cx.layout:park(original.pane)
        state.tabs={{id=12,session=9}}
        state.panes[1].tab=12
        state.panes[2].tab=12
        state.layouts[12]={tab=12,root={split="right",[1]={pane=1},[2]={pane=2}},floats={},focus=1}
        state.focus=1
        local existing=openScratch()[1]
        state.tick()
        local existingFloating=cx.session:pane(existing.pane).floating
        local focusBefore=state.focus
        local nextPaneBefore=state.nextPane
        local status,reason=tools.restoreSelected(cx,original.pane)
        eq(status,"failed")
        eq(reason,"该归属已有同类工具")
        eq(cx.session:pane(original.pane).parked,true)
        eq(cx.session:pane(existing.pane).floating,existingFloating)
        eq(state.focus,focusBefore)
        eq(state.nextPane,nextPaneBefore)
        eq(cx.session:pane(1).parked==true,false)
        eq(cx.session:pane(2).parked==true,false)
        eq(cx.session:pane(1)~=nil,true)
        eq(cx.session:pane(2)~=nil,true)

    elseif selectedCase=="bar_restore_unmanaged_pane_reports_unmanaged" then
        setup()
        state.addPane(3,{cwd="/work/project",tab=11,parked=true})
        local nextPaneBefore=state.nextPane
        local status,reason=tools.restoreSelected(cx,3)
        eq(status,"unmanaged")
        eq(reason,nil)
        eq(state.nextPane,nextPaneBefore)
        eq(cx.session:pane(3).parked,true)
        eq(#state.toasts,0)
        eq(state.samples,0)
        eq(cx.session:pane(1)~=nil,true)
        eq(cx.session:pane(2)~=nil,true)

    elseif selectedCase=="bar_restore_identity_change_preserves_site" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        local currentHost=cx.hosts.current
        cx.hosts.current=function() return {id=8,kind="local"} end
        local nextPaneBefore=state.nextPane
        local status,reason=tools.restoreSelected(cx,scratch.pane)
        cx.hosts.current=currentHost
        eq(status,"failed")
        eq(reason,"工具身份未确认；未恢复或移动任何工具。")
        eq(cx.session:pane(scratch.pane).parked,true)
        eq(#state.toasts,1)
        eq(state.samples,0)
        eq(state.nextPane,nextPaneBefore)
        eq(cx.session:pane(1)~=nil,true)
        eq(cx.session:pane(2)~=nil,true)

    elseif selectedCase=="bar_restore_partial_failure_keeps_pane" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        local float=cx.layout.float
        cx.layout.float=function() return false,"float rejected" end
        local nextPaneBefore=state.nextPane
        local status,reason=tools.restoreSelected(cx,scratch.pane)
        cx.layout.float=float
        eq(status,"failed")
        eq(reason,"float rejected")
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(cx.session:pane(scratch.pane).floating,false)
        eq(cx.session:pane(scratch.pane)~=nil,true)
        eq(state.samples,0)
        eq(state.nextPane,nextPaneBefore)
        eq(cx.session:pane(2).parked==true,false)
        eq(cx.session:pane(1)~=nil,true)
        eq(cx.session:pane(2)~=nil,true)

    elseif selectedCase=="bar_restore_cross_session_switches_first" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.currentSession=10
        local switches=0
        cx.sessions.switch=function(_,id)
            eq(id,9)
            eq(cx.session:pane(scratch.pane).parked,true)
            switches+=1
            state.currentSession=id
            return true
        end
        eq(tools.restoreSelected(cx,scratch.pane),"restored")
        eq(switches,1)
        eq(state.currentSession,9)
        eq(cx.session:pane(scratch.pane).tab,11)
        eq(state.samples,0)

    elseif selectedCase=="bar_restore_session_switch_failure_stops" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.currentSession=10
        cx.sessions.switch=function() return true end
        eq(tools.restoreSelected(cx,scratch.pane),"failed")
        eq(state.currentSession,10)
        eq(cx.session:pane(scratch.pane).parked,true)
        eq(state.samples,0)

    elseif selectedCase=="bar_restore_no_landing_falls_back" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.tabs={}
        eq(tools.restoreSelected(cx,scratch.pane),"fallback")
        eq(cx.session:pane(scratch.pane).parked,true)
        state.tabs={{id=11,session=9}}
        state.panes[1].floating=true
        state.panes[2].floating=true
        eq(tools.restoreSelected(cx,scratch.pane),"fallback")
        eq(cx.session:pane(scratch.pane).parked,true)
        eq(state.nextPane,31)
        eq(state.samples,0)

    elseif selectedCase=="bar_restore_exited_falls_back" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.panes[scratch.pane].exited=7
        eq(tools.restoreSelected(cx,scratch.pane),"fallback")
        eq(cx.session:pane(scratch.pane).parked,true)
        eq(cx.session:pane(scratch.pane).exited,7)
        eq(#state.runCallbacks,0)
        eq(state.samples,0)

    elseif selectedCase=="bar_restore_float_failure_commits_actual_destination"
        or selectedCase=="bar_restore_float_failure_rolls_back_unmoved_owner" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.tabs={{id=12,session=9},{id=13,session=9}}
        state.panes[1].tab=12
        state.panes[2].tab=13
        state.layouts[12]={tab=12,root={pane=1},floats={},focus=1}
        state.layouts[13]={tab=13,root={pane=2},floats={},focus=2}
        state.focus=1
        local moved=selectedCase=="bar_restore_float_failure_commits_actual_destination"
        local saves=0
        local save=state.identity.save
        state.identity.save=function(record) saves+=1; return save(record) end
        local float=cx.layout.float
        cx.layout.float=function(_,id)
            if not moved then cx.layout:move_to_tab(id,13,{focus=false}) end
            return false,"float rejected"
        end
        local status,reason=tools.restoreSelected(cx,scratch.pane)
        cx.layout.float=float
        state.identity.save=save
        eq(status,"failed")
        eq(reason,"float rejected")
        eq(saves,moved and 1 or 0)
        local expectedTab=11
        if moved then expectedTab=12 end
        eq(state.identity.records()[1].originTab,expectedTab)
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(cx.session:pane(scratch.pane).tab,moved and 12 or 13)
        -- Restore the original tab only in the fixture to probe the ownership index
        -- through the public open command; production must not roll back layout.
        if not moved then
            table.insert(state.tabs,{id=11,session=9})
            state.panes[1].tab=11
            state.layouts[11]={tab=11,root={pane=1},floats={},focus=1}
        end
        state.focus=1
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(cx.session:pane(scratch.pane).tab,expectedTab)
        eq(state.samples,0)

    elseif selectedCase=="parked_restore_returns_origin_tab" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.tabs={{id=11,session=9},{id=12,session=9}}
        state.addPane(3,{cwd="/work/project",tab=12})
        state.layouts[12]={tab=12,root={pane=3},floats={},focus=3}
        state.focus=3
        state.pickHandler=chooseFirst
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(scratch.pane).tab,11)
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(cx.session:focused(),scratch.pane)

    elseif selectedCase=="orphan_restore_reassigns_tab" then
        setup()
        local scratch=openScratch()[1]
        cx.layout:park(scratch.pane)
        state.tabs={{id=12,session=9}}
        state.panes[1].tab=12
        state.panes[2].tab=12
        state.layouts[12]={tab=12,root={split="right",[1]={pane=1},[2]={pane=2}},floats={},focus=1}
        state.focus=1
        state.pickHandler=chooseFirst
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(cx.session:pane(scratch.pane).tab,12)
        eq(cx.session:focused(),scratch.pane)
        state.focus=2
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].pane,scratch.pane)

    elseif selectedCase=="orphan_conflict_preserves_both_instances" then
        setup()
        local original=openScratch()[1]
        cx.layout:park(original.pane)
        state.tabs={{id=12,session=9}}
        state.panes[1].tab=12
        state.panes[2].tab=12
        state.layouts[12]={tab=12,root={split="right",[1]={pane=1},[2]={pane=2}},floats={},focus=1}
        state.focus=1
        local instances=openScratch()
        eq(#instances,2)
        local existing=instances[2]
        eq(existing.pane~=original.pane,true)
        state.pickHandler=function(opts)
            if opts.placeholder=="选择恢复的临时终端" then
                for _,item in ipairs(opts.items) do if item.tool.pane==original.pane then return item end end
            end
            if opts.placeholder=="该归属已有临时终端" then return opts.items[1] end
            return chooseFirst(opts)
        end
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(original.pane).parked,true)
        eq(cx.session:pane(existing.pane).parked==true,false)
        eq(cx.session:focused(),existing.pane)
        eq(#toolPanes(),2)

    elseif selectedCase=="source_close_keeps_tool" then
        setup()
        local scratch=openScratch()[1]
        state.panes[1]=nil
        state.events.pane_closed({pane=1},cx)
        eq(cx.session:pane(scratch.pane).parked==true,false)
        eq(cx.session:pane(scratch.pane).exited,nil)
        eq(#toolPanes(),1)

    elseif selectedCase=="reload_adopts_record_with_live_pane" then
        setup()
        local original=openScratch()[1]
        local freshTools=fresh("tools")
        freshTools.register({terminalKeybinding="ctrl+b>t",lazygitKeybinding="",endToolKeybinding=""},resolver(),nil)
        state.focus=1
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].pane,original.pane)
        eq(cx.session:focused(),original.pane)
        cx.layout:park(original.pane)
        eq(cx.session:pane(original.pane).parked,true)
        eq(#state.toasts,0)
        -- A record whose pane is gone authorizes nothing and blocks nothing.
        cx.layout:close(original.pane)
        eq(cx.session:pane(original.pane),nil)
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].pane~=original.pane,true)

    elseif selectedCase=="process_state_does_not_gate_management" then
        setup()
        -- No process inventory at all: ownership still comes from the pane id.
        state.processInvalid=true
        local scratch=openScratch()[1]
        eq(#toolPanes(),1)
        eq(cx.session:focused(),scratch.pane)
        cx.layout:park(scratch.pane)
        eq(cx.session:pane(scratch.pane).parked,true)
        eq(#state.toasts,0)
        state.pickHandler=chooseFirst
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(cx.session:focused(),scratch.pane)
        state.processInvalid=false

    elseif selectedCase=="frozen_process_sample_never_blocks_actions" then
        setup()
        local scratch=openScratch()[1]
        eq(state.settleCalls,0)
        -- A frozen sampler is the state a busy full-screen tool can create. No
        -- action may consult it or wait for it.
        state.frozenSample=state.samples+1
        cx.layout:park(scratch.pane)
        eq(cx.session:pane(scratch.pane).parked,true)
        eq(#state.toasts,0)
        eq(state.samples,0)
        state.frozenSample=nil

    elseif selectedCase=="ambiguous_split_blocks_retry" then
        setup()
        state.splitMode="throw_after_create"
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        state.splitMode=nil
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        local uncertain=toolPanes()[1].pane
        cx.layout:close(uncertain)
        state.tick()
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].pane~=uncertain,true)
        eq(cx.session:focused(),toolPanes()[1].pane)

    elseif selectedCase=="reuse_restores_layout_without_process_sampling" then
        setup()
        local original=openScratch()[1]
        cx.layout:dock(original.pane,2,"down")
        cx.layout:float(original.pane,1,"tl")
        state.focus=1
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(cx.session:pane(original.pane).floating,true)
        eq(cx.session:focused(),original.pane)
        local corner
        for _,entry in ipairs(cx.session:layout(11).floats) do
            if entry.pane==original.pane then corner=entry.corner end
        end
        eq(corner,"br")
        eq(state.samples,0)
        eq(state.settleCalls,0)

    elseif selectedCase=="restarted_shell_pane_remains_manageable" then
        setup()
        local original=openScratch()[1]
        local pane=cx.session:pane(original.pane)
        -- Native Restart keeps the pane id but starts a new shell generation.
        state.processByPid[pane.shellPid].started+=1
        pane.cwd="/work/restarted-shell"
        state.focus=1
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(cx.session:focused(),original.pane)
        eq(state.toasts[#state.toasts]~=nil,false)
        cx.layout:park(original.pane)
        eq(cx.session:pane(original.pane).parked,true)
        state.pickHandler=chooseFirst
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(original.pane).parked,false)
        eq(cx.session:focused(),original.pane)
        state.pickHandler=function(options)
            for _,item in ipairs(options.items) do if item.id=="end" then return item end end
            return nil
        end
        state.commands.end_tool.run(cx)
        eq(cx.session:pane(original.pane),nil)

    elseif selectedCase=="end_confirmation_reports_live_pane" then
        setup()
        local original=openScratch()[1]
        local pane=cx.session:pane(original.pane)
        pane.title="kiku tool title"
        pane.busy=true
        pane.running={line="nvim notes.md",ms=12}
        local captured
        state.pickHandler=function(options) captured=options; return nil end
        state.commands.end_tool.run(cx)
        eq(captured~=nil,true)
        eq(captured.placeholder,"确认结束工具？未知或运行中的任务可能一并结束。")
        local ended
        for _,item in ipairs(captured.items) do if item.id=="end" then ended=item end end
        eq(ended~=nil,true)
        eq(ended.label,"结束此窗格")
        eq(ended.detail:find("标题 kiku tool title",1,true)~=nil,true)
        eq(ended.detail:find("目录 /work/project",1,true)~=nil,true)
        eq(ended.detail:find("前台命令 nvim notes.md",1,true)~=nil,true)
        eq(cx.session:pane(original.pane)~=nil,true)
        pane.busy=false
        pane.running=nil
        captured=nil
        state.commands.end_tool.run(cx)
        local idle
        for _,item in ipairs(captured.items) do if item.id=="end" then idle=item end end
        eq(idle.detail:find("无前台命令",1,true)~=nil,true)
        eq(cx.session:pane(original.pane)~=nil,true)

    elseif selectedCase=="restart_during_token_preparation_still_creates" then
        setup()
        local original=openScratch()[1]
        local pane=cx.session:pane(original.pane)
        pane.cwd="/work/new-context"
        state.focus=original.pane
        state.deferProcess=true
        state.commands.open_terminal.run(cx)
        state.processByPid[pane.shellPid].started+=1
        state.deferProcess=false
        state.flushProcess()
        eq(#toolPanes(),2)
        eq(toolPanes()[2].cwd,"/work/new-context")
        eq(cx.session:focused(),toolPanes()[2].pane)

    elseif selectedCase=="definite_split_failure_releases_reservation" then
        setup()
        state.splitMode="return_nil"
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),0)
        state.splitMode=nil
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(cx.session:focused(),toolPanes()[1].pane)

    elseif selectedCase=="default_layout_preserves_unrelated_split" then
        setup()
        state.focus=2
        state.commands.open_lazygit.run(cx)
        local lazygit=toolPanes()[1].pane
        local root=cx.session:layout(11).root
        eq(root[1].pane,1)
        eq(root[2].pane,2)
        state.tick()
        eq(cx.session:pane(lazygit).floating,true)
        local float=cx.session:layout(11).floats[1]
        eq(float.pane,lazygit)
        eq(float.over,2)
        eq(float.corner,"br")
        cx.layout:float(lazygit,2,"tl")
        state.focus=2
        state.commands.open_lazygit.run(cx)
        local corner
        for _,entry in ipairs(cx.session:layout(11).floats) do
            if entry.pane==lazygit then corner=entry.corner end
        end
        eq(corner,"br")
        eq(#toolPanes(),1)
        state.commands.open_terminal.run(cx)
        local scratch=toolPanes()[2].pane
        local scratchOver
        for _,entry in ipairs(cx.session:layout(11).floats) do
            if entry.pane==scratch then scratchOver=entry.over end
        end
        eq(scratchOver,2)
        cx.layout:dock(scratch,2,"down")
        state.focus=2
        state.commands.open_terminal.run(cx)
        float=cx.session:layout(11).floats[1]
        for _,entry in ipairs(cx.session:layout(11).floats) do
            if entry.pane==scratch then float=entry end
        end
        eq(float.pane,scratch)
        eq(float.over,2)
        eq(float.corner,"br")
        root=cx.session:layout(11).root
        eq(root[1].pane,1)
        eq(root[2].pane,2)
        eq(#toolPanes(),2)

    elseif selectedCase=="source_restart_does_not_block_target_reuse" then
        setup()
        local scratch=openScratch()[1].pane
        state.focus=1
        state.commands.open_lazygit.run(cx)
        local lazygit=toolPanes()[2].pane
        cx.layout:float(lazygit,2,"tl")
        state.focus=scratch
        state.processByPid[cx.session:pane(scratch).shellPid].started+=1
        state.commands.open_lazygit.run(cx)
        local corner
        for _,float in ipairs(cx.session:layout(11).floats) do
            if float.pane==lazygit then corner=float.corner end
        end
        eq(corner,"br")
        eq(cx.session:focused(),lazygit)
        eq(#toolPanes(),2)

    elseif selectedCase=="tool_current_cwd_drives_new_instance" then
        setup()
        local original=openScratch()[1].pane
        cx.session:pane(original).cwd="/work/from-inside-tool"
        state.commands.open_terminal.run(cx)
        local instances=toolPanes()
        eq(#instances,2)
        eq(instances[1].pane,original)
        eq(instances[2].cwd,"/work/from-inside-tool")
        eq(cx.session:focused(),instances[2].pane)
        state.focus=1
        state.commands.open_terminal.run(cx)
        eq(cx.session:focused(),original)
        eq(cx.session:pane(original).cwd,"/work/from-inside-tool")
        eq(#toolPanes(),2)

    elseif selectedCase=="incomplete_process_inventory_does_not_block_reuse" then
        setup()
        local scratch=openScratch()[1].pane
        state.focus=1
        state.commands.open_lazygit.run(cx)
        local lazygit=toolPanes()[2].pane
        cx.layout:float(lazygit,2,"tl")
        state.focus=scratch
        state.inventoryIncomplete=true
        state.commands.open_lazygit.run(cx)
        local corner
        for _,float in ipairs(cx.session:layout(11).floats) do
            if float.pane==lazygit then corner=float.corner end
        end
        eq(corner,"br")
        eq(cx.session:focused(),lazygit)
        eq(#toolPanes(),2)
        state.inventoryIncomplete=false

    elseif selectedCase=="exception_without_observed_pane_blocks_retry" then
        setup()
        state.splitMode="throw_before_create"
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),0)
        state.splitMode=nil
        state.tick()
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),0)
        eq(cx.session:focused(),1)

    elseif selectedCase=="native_block_sources_open_and_reuse_tools" then
        setup()
        state.panes[1].kind="agent"
        state.panes[1].busy=true
        state.panes[1].running={line="omp",ms=500}
        state.panes[2].kind="git"
        state.panes[2].path="/another/repository"
        state.commands.open_terminal.run(cx)
        local scratch=toolPanes()[1]
        eq(#toolPanes(),1)
        eq(scratch.cwd,"/work/project")
        eq(scratch.floating,true)
        eq(cx.session:focused(),scratch.pane)
        eq(cx.session:layout(11).floats[1].over,1)
        state.focus=2
        state.commands.open_lazygit.run(cx)
        local lazygit=toolPanes()[2]
        eq(#toolPanes(),2)
        eq(lazygit.cwd,"/work/project")
        eq(lazygit.floating,true)
        state.tick()
        eq(cx.session:focused(),lazygit.pane)
        state.focus=1
        state.commands.open_lazygit.run(cx)
        eq(cx.session:focused(),lazygit.pane)
        state.focus=2
        state.commands.open_terminal.run(cx)
        eq(cx.session:focused(),scratch.pane)
        eq(#toolPanes(),2)
        eq(cx.session:pane(1).kind,"agent")
        eq(cx.session:pane(1).running.line,"omp")
        eq(cx.session:pane(2).kind,"git")
        cx.layout:park(scratch.pane)
        eq(cx.session:pane(scratch.pane).parked,true)
        state.pickHandler=chooseFirst
        state.commands.restore_tools.run(cx)
        eq(cx.session:pane(scratch.pane).parked,false)
        eq(cx.session:focused(),scratch.pane)
        eq(#toolPanes(),2)

    elseif selectedCase=="native_block_unknown_cwd_does_not_guess_path" then
        setup()
        state.panes[1].kind="git"
        state.panes[1].cwd=""
        state.panes[1].path="/another/repository"
        state.commands.open_terminal.run(cx)
        state.commands.open_lazygit.run(cx)
        eq(#toolPanes(),0)
        eq(cx.session:focused(),1)
        state.panes[1].kind="file"
        state.panes[1].cwd=nil
        state.panes[1].path="/work/project/notes.md"
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),0)
        state.panes[1].cwd="/work/project"
        state.commands.open_terminal.run(cx)
        local opened=toolPanes()[1]
        eq(#toolPanes(),1)
        eq(opened.cwd,"/work/project")
        eq(cx.session:focused(),opened.pane)

    elseif selectedCase=="remote_native_block_stays_rejected" then
        setup()
        state.panes[1].kind="agent"
        local localHost=cx.hosts.current
        cx.hosts.current=function() return {id=70,kind="remote"} end
        state.commands.open_terminal.run(cx)
        state.commands.open_lazygit.run(cx)
        eq(#toolPanes(),0)
        eq(cx.session:focused(),1)
        cx.hosts.current=localHost
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].cwd,"/work/project")

    elseif selectedCase=="creation_presents_tool_without_typing" then
        setup()
        state.commands.open_terminal.run(cx)
        local during=toolPanes()[1]
        eq(#toolPanes(),1)
        eq(during.floating,true)
        eq(cx.session:focused(),during.pane)
        eq(#state.toasts,0)
        local typed=0
        for _,call in ipairs(state.runCallbacks) do
            if call.pane==during.pane then typed+=1 end
        end
        eq(typed,0)
        local record
        for path,value in pairs(state.identityFiles) do
            if path:match("^/virtual/plugin%-data/tools/[0-9a-f]+%.json$") then record=value end
        end
        eq(record~=nil,true)
        eq(record.pid,state.panes[during.pane].shellPid)
        eq(#state.layouts[11].floats,1)
        eq(#state.toasts,0)

    elseif selectedCase=="lazygit_launches_through_launch_command" then
        setup()
        state.commands.open_lazygit.run(cx)
        local opened=toolPanes()[1]
        eq(#toolPanes(),1)
        eq(opened.kind,"agent")
        eq(opened.floating,true)
        eq(cx.session:focused(),opened.pane)
        eq(#state.runCallbacks,0)
        local launch
        for _,entry in ipairs(state.splitLaunches) do
            if entry.pane==opened.pane then launch=entry end
        end
        eq(launch~=nil,true)
        eq(launch.cwd,"/work/project")
        eq(launch.command:find("/usr/bin/env PATH=",1,true)~=nil,true)
        eq(launch.command:find("lazygit",1,true)~=nil,true)
        state.tick()
        eq(#state.runCallbacks,0)

    elseif selectedCase=="silent_start_records_identity_without_typing" then
        setup()
        state.commands.open_terminal.run(cx)
        local opened=toolPanes()[1]
        eq(#toolPanes(),1)
        eq(opened.kind,"terminal")
        eq(opened.cwd,"/work/project")
        local typed=0
        for _,call in ipairs(state.runCallbacks) do
            if call.pane==opened.pane then typed+=1 end
        end
        eq(typed,0)
        local token
        for path in pairs(state.identityFiles) do
            local found=path:match("^/virtual/plugin%-data/tools/([0-9a-f]+)%.json$")
            if found then token=found end
        end
        eq(token~=nil,true)
        eq(state.identityFiles["/virtual/plugin-data/tool-start/"..token.."/pid"],
            tostring(state.panes[opened.pane].shellPid))
        state.pickHandler=function(options)
            for _,item in ipairs(options.items) do if item.id=="end" then return item end end
            return nil
        end
        state.commands.end_tool.run(cx)
        eq(cx.session:pane(opened.pane),nil)
        eq(state.identityFiles["/virtual/plugin-data/tool-start/"..token.."/pid"],nil)
        eq(state.directories["/virtual/plugin-data/tool-start/"..token],nil)

    elseif selectedCase=="unsupported_shell_reports_and_keeps_pane" then
        setup()
        state.shellProgram="/usr/bin/perl"
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        local last=state.toasts[#state.toasts]
        eq(last.level,"error")
        eq(last.detail:find("不支持")~=nil,true)
        local paneId=toolPanes()[1].pane
        state.focus=1
        state.commands.open_terminal.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].pane,paneId)
        eq(cx.session:focused(),paneId)

    elseif selectedCase=="lazygit_falls_back_to_login_path" then
        setup()
        state.env.PATH="/usr/bin:/bin"
        state.loginPath="/opt/homebrew/bin:/usr/bin:/bin"
        state.existingPaths={
            ["/bin/zsh"]=true,["/usr/bin/git"]=true,["/opt/homebrew/bin/lazygit"]=true,
        }
        tools.register({terminalKeybinding="",lazygitKeybinding="",endToolKeybinding=""},
            fresh("executables").new({}),nil)
        state.commands.open_lazygit.run(cx)
        local opened=toolPanes()[1]
        eq(#toolPanes(),1)
        eq(opened.cwd,"/work/project")
        eq(state.loginProbes,1)
        local launched
        for _,entry in ipairs(state.splitLaunches) do
            if entry.pane==opened.pane then launched=entry.command end
        end
        eq(launched~=nil,true)
        eq(launched:find("/opt/homebrew/bin/lazygit",1,true)~=nil,true)
        eq(launched:find("/opt/homebrew/bin:/usr/bin:/bin",1,true)~=nil,true)
        state.commands.open_lazygit.run(cx)
        eq(#toolPanes(),1)
        eq(state.loginProbes,1)

    elseif selectedCase=="lazygit_gets_login_path_when_resolved" then
        setup()
        state.env.PATH="/usr/bin:/bin"
        state.loginPath="/Users/kiku/.local/bin:/opt/homebrew/bin:/usr/bin:/bin"
        state.existingPaths={
            ["/bin/zsh"]=true,["/usr/bin/git"]=true,["/usr/bin/lazygit"]=true,
        }
        tools.register({terminalKeybinding="",lazygitKeybinding="",endToolKeybinding=""},
            fresh("executables").new({}),nil)
        state.commands.open_lazygit.run(cx)
        local opened=toolPanes()[1]
        eq(#toolPanes(),1)
        eq(state.loginProbes,1)
        local launched
        for _,entry in ipairs(state.splitLaunches) do
            if entry.pane==opened.pane then launched=entry.command end
        end
        eq(launched~=nil,true)
        eq(launched:find("/usr/bin/lazygit",1,true)~=nil,true)
        -- lazygit's own editor/merge tools must see the interactive login PATH
        -- even when git and lazygit resolved from the daemon PATH.
        eq(launched:find("/Users/kiku/.local/bin",1,true)~=nil,true)
        eq(launched:find("/opt/homebrew/bin",1,true)~=nil,true)

    elseif selectedCase=="missing_program_still_reports_failure" then
        setup()
        state.existingPaths={["/bin/zsh"]=true,["/usr/bin/git"]=true}
        tools.register({terminalKeybinding="",lazygitKeybinding="",endToolKeybinding=""},
            fresh("executables").new({}),nil)
        state.commands.open_lazygit.run(cx)
        eq(#toolPanes(),0)
        local last=state.toasts[#state.toasts]
        eq(last.level,"error")
        eq(last.title,"无法打开 lazygit")
        eq(last.detail:find("executables.lazygit",1,true)~=nil,true)

    elseif selectedCase=="lazygit_non_git_source_refuses" then
        setup()
        state.isGitRepo=false
        state.commands.open_lazygit.run(cx)
        eq(#toolPanes(),0)
        eq(state.repoChecks,1)
        local last=state.toasts[#state.toasts]
        eq(last.level,"error")
        eq(last.title,"无法打开 lazygit")
        eq(last.detail:find("不是 Git 仓库",1,true)~=nil,true)
        eq(cx.session:focused(),1)
        state.isGitRepo=true
        state.commands.open_lazygit.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].floating,true)
        eq(state.repoChecks,2)

    elseif selectedCase=="lazygit_repo_check_aborts_on_source_change" then
        setup()
        state.deferProcess=true
        state.commands.open_lazygit.run(cx)
        state.panes[1].cwd="/work/changed-during-repo-check"
        state.deferProcess=false
        state.flushProcess()
        eq(#toolPanes(),0)
        eq(state.toasts[#state.toasts].title,"Kiku 助手来源已变化")
        eq(state.repoChecks,1)
        state.panes[1].cwd="/work/project"
        state.commands.open_lazygit.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].floating,true)

    elseif selectedCase=="native_block_cwd_change_aborts_creation" then
        setup()
        state.panes[1].kind="git"
        state.deferProcess=true
        state.commands.open_lazygit.run(cx)
        state.panes[1].cwd="/work/changed-repository"
        state.deferProcess=false
        state.flushProcess()
        eq(#toolPanes(),0)
        eq(cx.session:focused(),1)
        state.commands.open_lazygit.run(cx)
        eq(#toolPanes(),1)
        eq(toolPanes()[1].cwd,"/work/changed-repository")
        eq(toolPanes()[1].floating,true)

    elseif selectedCase=="nvim_opens_tiled_editor_and_reuses_by_tab_cwd" then
        setup()
        local function registerNvim()
            return fresh("nvim").register({nvimKeybinding=""},{
                ready=function() return true end,
                path=function() return "/opt/homebrew/bin/nvim" end,
                env="/usr/bin:/bin",
            },nil)
        end
        registerNvim()
        eq(state.commands.open_nvim~=nil,true)
        state.commands.open_nvim.run(cx)
        local toolPanesNvim={}
        for _,pane in ipairs(cx.session:panes()) do
            if pane.pane>=30 then table.insert(toolPanesNvim,pane) end
        end
        eq(#toolPanesNvim,1)
        local opened=toolPanesNvim[1]
        eq(opened.kind,"agent")
        eq(opened.floating==true,false)
        eq(opened.tab,11)
        eq(cx.session:focused(),opened.pane)
        local launch
        for _,entry in ipairs(state.splitLaunches) do
            if entry.pane==opened.pane then launch=entry end
        end
        eq(launch~=nil,true)
        eq(launch.cwd,"/work/project")
        eq(launch.command:find("PATH='/usr/bin:/bin'",1,true)~=nil,true)
        eq(launch.command:find("/opt/homebrew/bin/nvim",1,true)~=nil,true)
        -- The directory argument keeps editor configs from chdir-ing to their own default.
        eq(launch.command:find("'/work/project'",1,true)~=nil,true)
        eq(#state.runCallbacks,0)
        local records=state.kv["nvim.panes"]
        eq(type(records),"table")
        eq(#records,1)
        eq(records[1].pane,opened.pane)
        eq(records[1].tab,11)
        eq(records[1].cwd,"/work/project")
        state.focus=1
        state.commands.open_nvim.run(cx)
        eq(#toolPanesNvim,1)
        eq(cx.session:focused(),opened.pane)
        state.focus=2
        state.panes[2].cwd="/work/other"
        state.commands.open_nvim.run(cx)
        local after={}
        for _,pane in ipairs(cx.session:panes()) do
            if pane.pane>=30 then table.insert(after,pane) end
        end
        eq(#after,2)

    elseif selectedCase=="nvim_reuse_survives_reload_and_stale_records_drop" then
        setup()
        local function registerNvim()
            fresh("nvim").register({nvimKeybinding=""},{
                ready=function() return true end,
                path=function() return "/opt/homebrew/bin/nvim" end,
                env="/usr/bin:/bin",
            },nil)
        end
        registerNvim()
        state.commands.open_nvim.run(cx)
        local opened
        for _,pane in ipairs(cx.session:panes()) do
            if pane.pane>=30 then opened=pane end
        end
        eq(opened~=nil,true)
        -- A reloaded window reads the record from kv and focuses the same pane.
        state.focus=1
        registerNvim()
        state.commands.open_nvim.run(cx)
        eq(cx.session:focused(),opened.pane)
        eq(#(state.kv["nvim.panes"] or {}),1)
        -- A record whose pane is no longer live (here: already exited) is dropped.
        state.panes[opened.pane].exited=0
        state.focus=1
        registerNvim()
        state.commands.open_nvim.run(cx)
        local records=state.kv["nvim.panes"]
        eq(#records,1)
        eq(records[1].pane~=opened.pane,true)

    elseif selectedCase=="nvim_pane_closed_cleans_record" then
        setup()
        fresh("nvim").register({nvimKeybinding=""},{
            ready=function() return true end,
            path=function() return "/opt/homebrew/bin/nvim" end,
            env="/usr/bin:/bin",
        },nil)
        state.commands.open_nvim.run(cx)
        local opened
        for _,pane in ipairs(cx.session:panes()) do
            if pane.pane>=30 then opened=pane end
        end
        eq(opened~=nil,true)
        -- Tern closes a Launch.command pane when its program exits; the
        -- plugin only reacts to pane_closed and never polls pane state.
        state.events.pane_closed({pane=opened.pane},cx)
        eq(#(state.kv["nvim.panes"] or {}),0)
        -- Records left over while the plugin was unloaded are pruned once on
        -- window_start, without touching any live pane.
        state.kv["nvim.panes"]={{pane=999,host=7,session=9,tab=11,cwd="/work/project"}}
        state.events.window_start(cx)
        eq(#(state.kv["nvim.panes"] or {}),0)
        eq(#state.timers,0)

    elseif selectedCase=="nvim_missing_program_hides_and_reports" then
        setup()
        fresh("nvim").register({nvimKeybinding=""},{
            ready=function() return false end,
            path=function() return nil end,
            env="/usr/bin:/bin",
        },nil)
        eq(state.commands.open_nvim.available(),false)
        state.commands.open_nvim.run(cx)
        eq(#toolPanes(),0)
        local last=state.toasts[#state.toasts]
        eq(last.level,"error")
        eq(last.title,"无法打开 nvim")
        eq(last.detail:find("executables.nvim",1,true)~=nil,true)

    elseif selectedCase=="nvim_object_rejects_changed_target" then
        setup()
        local module=fresh("nvim")
        module.register({nvimKeybinding=""},{
            ready=function() return true end,
            path=function() return "/opt/homebrew/bin/nvim" end,
            env="/usr/bin:/bin",
        },nil)
        state.panes[2].cwd="/work/other"
        module.openObject(cx,{pane=2,host=7,session=9,tab=11,cwd="/work/other"})
        local opened
        for _,pane in ipairs(cx.session:panes()) do
            if pane.pane>=30 then opened=pane end
        end
        eq(opened~=nil,true)
        eq(opened.cwd,"/work/other")
        eq(cx.session:focused(),opened.pane)
        module.openObject(cx,{pane=2,host=7,session=9,tab=11,cwd="/work/stale"})
        eq(#toolPanes(),1)
        eq(state.toasts[#state.toasts].title,"无法打开 nvim")

    elseif selectedCase=="nvim_unknown_cwd_does_not_guess" then
        setup()
        fresh("nvim").register({nvimKeybinding=""},{
            ready=function() return true end,
            path=function() return "/opt/homebrew/bin/nvim" end,
            env="/usr/bin:/bin",
        },nil)
        state.panes[1].cwd=""
        state.commands.open_nvim.run(cx)
        eq(#toolPanes(),0)
        eq(state.toasts[#state.toasts].title,"无法打开 nvim")

    else
        error("unknown code validation case: "..tostring(selectedCase))
    end
    print(selectedCase..": "..tostring(checks).." checks")
end
