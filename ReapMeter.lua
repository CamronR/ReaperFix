local ADDON_NAME, ns = ...

-- ReapMeter
-- Devourer DH dual-phase meter for Reap threshold readiness.
--
-- The bar answers "if I press Reap right now, will the next threshold be
-- crossed?" The "next threshold" depends on which phase you're in:
--
--   Build phase (no Void Metamorphosis form): threshold is 50 stacks of the
--     VM build buff (1225789). Reap consumes SF and adds them to VM stacks.
--     Reaching 50 unlocks the VM cast.
--   VM phase (Void Metamorphosis form active, 1217607): threshold is 30
--     stacks of Collapsing Star (1227702). Reap consumes SF and adds them
--     to CS stacks. Reaching 30 unlocks the CS cast.
--
-- Same Reap mechanic, different bucket per phase (sc_demon_hunter.cpp:3618).
--
-- Reap consumption capacity:
--   base                       4 souls (Devourer Shattered Souls effectN(2))
--   with Moment of Craving up  +6 souls = 10 total
-- The SF bar's max is bound to this capacity, so the C++ StatusBar engine
-- clamps secret SF stacks to "what Reap can actually consume". A combined
-- fill that crosses the threshold == Reap triggers the next phase ability.
--
-- Data sources:
--   CS (1227702), VM stack (1225789), VM form (1217607): direct
--     GetPlayerAuraBySpellID. All NeverSecret in combat.
--   SF (1245577 + variants): aura spellId is secret. Read via CDM's
--     itemFramePool: pull the auraInstanceID off the matching frame as a
--     plain field, then C_UnitAuras.GetAuraDataByAuraInstanceID for stacks.
--   MoC (1238495): CDM piggyback for IID; existence is enough.
--
-- CDM tracking is required for MoC and SF (their spellIds are secret in
-- combat). /rm setup adds CS, VM, MoC, and SF to CDM TrackedBuff.

-- ============================================================
-- Localization
--
-- English values populate every key; locale blocks below override
-- individual entries. Unknown keys fall through the __index metamethod
-- and return the key string itself, mirroring the WeakAuras and ElvUI
-- pattern: a missing translation renders as "some_key" rather than
-- crashing on a nil concat. Translations: zhCN, zhTW (community).
-- ============================================================

local L = setmetatable({}, { __index = function(_, k) return k end })

L["debug_logging"]                = "Debug Logging"
L["debug_logging_desc"]           = "Print state changes (CS / SF / VM / MoC / phase) to chat."

L["soul_bar_section"]             = "Soul bar"
L["show_soul_bar"]                = "Show soul bar"
L["show_soul_bar_desc"]           = "Primary bar tracking VM/CS stacks and Soul Fragments toward the next phase ability."
L["bar_width"]                    = "Bar width"
L["bar_width_desc"]               = "Soul bar width in pixels."
L["bar_height"]                   = "Bar height"
L["bar_height_desc"]              = "Soul bar height in pixels."
L["font_size"]                    = "Font size"
L["font_size_desc"]               = "Pixel size of the growth and SF numeric labels."
L["font"]                         = "Font"
L["font_desc"]                    = "Font face for all numeric labels on both bars."
L["lock_soul_bar"]                = "Lock soul bar position"
L["lock_soul_bar_desc"]           = "Prevent dragging the soul bar."
L["show_moc_preview"]             = "Show MoC capacity preview"
L["show_moc_preview_desc"]        = "Show the dim Moment of Craving capacity estimate on the SF region when MoC isn't up."
L["show_cs_counter"]              = "Show Collapsing Star cast counter"
L["show_cs_counter_desc"]         = "Show the CS cast count (x0, x1, ...) to the right of the soul bar. Count persists while the UI is loaded; resets on reload."
L["reset_soul_pos"]               = "Reset"
L["reset_soul_pos_desc"]          = "Reset the soul bar to its default centered position."
L["soul_label_gap"]               = "Soul label gap"
L["soul_label_gap_desc"]          = "Horizontal gap between the threshold tick and the growth/SF labels (also applied to the CS counter offset)."
L["soul_label_y_offset"]          = "Soul label Y-offset"
L["soul_label_y_offset_desc"]     = "Vertical offset for the growth, SF, and CS counter labels."

L["fury_bar_section"]             = "Fury bar"
L["show_fury_bar"]                = "Show fury bar"
L["show_fury_bar_desc"]           = "Secondary bar showing current fury plus Reap's projected gain against the Void Ray threshold (100). Projection segments hide automatically in Void Metamorphosis."
L["fury_width_desc"]              = "Fury bar width in pixels."
L["fury_height_desc"]             = "Fury bar height in pixels."
L["fury_font_size"]               = "Fury value font"
L["fury_font_size_desc"]          = "Pixel size of the centered fury value."
L["show_fury_moc_preview"]        = "Show MoC capacity preview (fury)"
L["show_fury_moc_preview_desc"]   = "Show the dim Moment of Craving capacity estimate on the fury bar's soul projection when MoC isn't up."
L["show_consume_preview"]         = "Show Consume / Devour incoming fury"
L["show_consume_preview_desc"]    = "While Consume or Devour is being cast, paint a segment on the fury bar for the fury the cast will deliver on completion."
L["show_soul_immolation_preview"] = "Show Soul Immolation incoming fury"
L["show_soul_immolation_preview_desc"] = "While the Soul Immolation buff is active, paint a segment on the fury bar for the fury still to tick in over the buff's remaining duration."
L["lock_fury_bar"]                = "Lock fury bar position"
L["lock_fury_bar_desc"]           = "Prevent dragging the fury bar."
L["reset_fury_pos"]               = "Reset"
L["reset_fury_pos_desc"]          = "Reset the fury bar to its default position (below the soul bar)."
L["fury_label_x_offset"]          = "Fury label X-offset"
L["fury_label_x_offset_desc"]     = "Horizontal offset for the fury value label from the bar center."
L["fury_label_y_offset"]          = "Fury label Y-offset"
L["fury_label_y_offset_desc"]     = "Vertical offset for the fury value label from the bar center."

L["borders_labels_section"]       = "Borders & Labels"
L["border_thickness"]             = "Border thickness"
L["border_thickness_desc"]        = "Outer border thickness for both bars, in pixels."

L["colors_section"]               = "Colors"
L["colors_shared_section"]        = "Colors - Shared"
L["colors_soul_section"]          = "Colors - Soul bar"
L["colors_fury_section"]          = "Colors - Fury bar"
L["color_bg"]                     = "Background"
L["color_bg_desc"]                = "Frame background color (both bars)."
L["color_edge"]                   = "Outer edge"
L["color_edge_desc"]              = "1px outer border color (both bars)."
L["color_growth_build"]           = "Growth bar (build phase)"
L["color_growth_build_desc"]      = "Fill color of the growth bar while charging Void Metamorphosis."
L["color_threshold_build"]        = "Threshold tick (build phase)"
L["color_threshold_build_desc"]   = "Vertical tick drawn at 50 VM stacks."
L["color_beyond_build"]           = "Beyond threshold (build phase)"
L["color_beyond_build_desc"]      = "Dim backdrop of the overflow region during the build phase."
L["color_growth_vm"]              = "Growth bar (VM phase)"
L["color_growth_vm_desc"]         = "Fill color of the growth bar while charging Collapsing Star."
L["color_threshold_vm"]           = "Threshold tick (VM phase)"
L["color_threshold_vm_desc"]      = "Vertical tick drawn at 30 CS stacks."
L["color_beyond_vm"]              = "Beyond threshold (VM phase)"
L["color_beyond_vm_desc"]         = "Dim backdrop of the overflow region during VM phase."
L["color_sf_base"]                = "Soul Fragments (MoC inactive)"
L["color_sf_base_desc"]           = "SF bar color while Moment of Craving is not up (also tints the preview)."
L["color_sf_moc"]                 = "Soul Fragments (MoC active)"
L["color_sf_moc_desc"]            = "SF bar color while Moment of Craving is up."
L["color_moc_rail_fill"]          = "MoC duration bar (fill)"
L["color_moc_rail_fill_desc"]     = "Fill color of the Moment of Craving duration sub-rail."
L["color_moc_rail_track"]         = "MoC duration bar (track)"
L["color_moc_rail_track_desc"]    = "Track color of the Moment of Craving duration sub-rail."
L["color_number_label"]           = "Growth number text"
L["color_number_label_desc"]      = "Text color for the growth / CS-counter labels."
L["color_sf_number_label"]        = "SF number text"
L["color_sf_number_label_desc"]   = "Text color for the Soul Fragments count."
L["color_fury_fill"]              = "Current fury fill"
L["color_fury_fill_desc"]         = "Main fill segment showing current fury."
L["color_fury_consume"]           = "Consume incoming fury"
L["color_fury_consume_desc"]      = "Segment shown while Consume / Devour is being cast, representing the fury the cast will deliver on completion."
L["color_fury_soul_immolation"]   = "Soul Immolation incoming fury"
L["color_fury_soul_immolation_desc"] = "Segment shown while Soul Immolation is active, representing fury still to tick in."
L["color_fury_flat"]              = "Scythes Embrace flat"
L["color_fury_flat_desc"]         = "Segment for Reap's flat 10-fury cast bonus."
L["color_fury_soul"]              = "Soul projection"
L["color_fury_soul_desc"]         = "Segment for Reap's per-soul fury gain (4 fury/soul)."
L["color_fury_tick"]              = "100-fury tick"
L["color_fury_tick_desc"]         = "Vertical tick at the Void Ray cost threshold."
L["color_fury_label"]             = "Fury value text"
L["color_fury_label_desc"]        = "Color of the centered fury number."
L["reset_colors"]                 = "Reset to defaults"
L["reset_colors_desc"]            = "Reset every color above back to its original value."

L["cdm_section"]                  = "CDM Tracking"
L["cdm_add"]                      = "Add to CDM"
L["cdm_add_desc"]                 = "Add Collapsing Star, Void Metamorphosis, and Moment of Craving to CDM Tracked Buffs (reloads UI)."
L["cdm_remove"]                   = "Remove from CDM"
L["cdm_remove_desc"]              = "Move tracked spells back to CDM Hidden (reloads UI)."
L["cdm_restore"]                  = "Restore CDM snapshot"
L["cdm_restore_desc"]             = "Revert CDM to the snapshot captured before Reaper modified it (reloads UI)."

L["diagnostics_section"]          = "Debug"
L["diag_dump_state"]              = "Dump State"
L["diag_dump_state_desc"]         = "Print the addon's full current state to chat."
L["diag_dump_cdm"]                = "Dump CDM Frames"
L["diag_dump_cdm_desc"]           = "Print every CDM frame's state to chat."

L["slash_desc"]                   = "Open Reaper settings panel."

L["cdm_dialog_title"]             = "Reaper"
L["cdm_dialog_text"]              = "Reaper needs these spells in the Cooldown Manager:\n\n%s\n\nAdd them automatically? This will reload your UI."
L["cdm_dialog_accept"]            = "Add to CDM"
L["cdm_dialog_cancel"]            = "Not now"

L["msg_cdm_combat"]               = "Cannot modify CDM in combat, try out of combat."
L["msg_cdm_nothing"]              = "Nothing to change."
L["msg_cdm_missing"]              = "CooldownViewerSettings missing."
L["msg_cdm_no_provider"]          = "CDM data provider missing SetCooldownToCategory."
L["msg_cdm_setup"]                = "setup: moving %d spell(s) to CDM Tracked Buffs"
L["msg_cdm_unsetup"]              = "unsetup: moving %d spell(s) out of CDM"
L["msg_cdm_reload"]               = "%s, reloading UI..."
L["msg_cdm_not_found"]            = "Couldn't find %s in CDM's known cooldowns."
L["msg_cdm_already"]              = "%s (cdID=%d) already in %s."
L["msg_cdm_queued"]               = "queued %s (cdID=%d): %s -> %s"
L["msg_cdm_no_snapshot"]          = "No CDM snapshot stored. Nothing to restore."
L["msg_cdm_restoring"]            = "Restoring CDM layout snapshot, reloading UI..."
L["msg_cdm_setlayout_missing"]    = "C_CooldownViewer.SetLayoutData missing."
L["msg_settings_unavailable"]     = "Settings panel not available yet."
L["msg_font_fallback"]            = "font '%s' not found, falling back to %s"

L["phase_build"]                  = "build"
L["phase_vm"]                     = "VM"
L["ability_vm"]                   = "Void Metamorphosis"
L["ability_cs"]                   = "Collapsing Star"
L["ability_moc"]                  = "Moment of Craving"
L["ability_sf"]                   = "Soul Fragments"

L["row_soul_bar_position"]        = "Soul bar position"
L["row_fury_bar_position"]        = "Fury bar position"
L["row_all_colors"]               = "All colors"
L["row_tracked_spells"]           = "Tracked spells"
L["row_diagnostics"]              = "Diagnostics"

L["choose"]                       = "Choose..."

local locale = GetLocale()

if locale == "zhCN" then
    L["debug_logging"]                = "调试日志"
    L["debug_logging_desc"]           = "将状态变化（坍缩之星/灵魂碎片/虚空变形/噬欲时刻/阶值）输出到聊天框。"

    L["soul_bar_section"]             = "灵魂碎片条"
    L["show_soul_bar"]                = "显示灵魂碎片条"
    L["show_soul_bar_desc"]           = "主条，追踪虚空变形/坍缩之星层数和灵魂碎片，显示下一个阶值技能需要多少层。"
    L["bar_width"]                    = "条宽度"
    L["bar_width_desc"]               = "灵魂碎片条宽度(像素)。"
    L["bar_height"]                   = "条高度"
    L["bar_height_desc"]              = "灵魂碎片条高度(像素)。"
    L["font_size"]                    = "字体大小"
    L["font_size_desc"]               = "成长层数和灵魂碎片数字标签的像素大小。"
    L["font"]                         = "字体"
    L["font_desc"]                    = "两个条上所有数字标签的字体。"
    L["lock_soul_bar"]                = "锁定灵魂碎片条位置"
    L["lock_soul_bar_desc"]           = "禁止拖动灵魂碎片条。"
    L["show_moc_preview"]             = "显示噬欲时刻容量预览"
    L["show_moc_preview_desc"]        = "当噬欲时刻未激活时，在灵魂碎片区域显示暗淡的容量估算。"
    L["show_cs_counter"]              = "显示坍缩之星施法计数"
    L["show_cs_counter_desc"]         = "在灵魂碎片条右侧显示坍缩之星施法次数(x0、x1...)。UI加载期间计数持续，重载时重置。"
    L["reset_soul_pos"]               = "重置"
    L["reset_soul_pos_desc"]          = "将灵魂碎片条重置到默认居中位置。"
    L["soul_label_gap"]               = "灵魂碎片标签间距"
    L["soul_label_gap_desc"]          = "阈值刻度线与成长/灵魂碎片标签的水平间距(也应用于坍缩之星计数偏移)。"
    L["soul_label_y_offset"]          = "灵魂碎片标签Y偏移"
    L["soul_label_y_offset_desc"]     = "成长、灵魂碎片和坍缩之星计数标签的垂直偏移。"

    L["fury_bar_section"]             = "恶魔之怒条"
    L["show_fury_bar"]                = "显示恶魔之怒条"
    L["show_fury_bar_desc"]           = "副条，显示当前恶魔之怒以及收割对虚空射线阈值(100)的预计增益。在虚空变形阶值的变身值自动隐藏。"
    L["fury_width_desc"]              = "恶魔之怒条宽度(像素)。"
    L["fury_height_desc"]             = "恶魔之怒条高度(像素)。"
    L["fury_font_size"]               = "恶魔之怒数值字体大小"
    L["fury_font_size_desc"]          = "居中恶魔之怒数值的像素大小。"
    L["show_fury_moc_preview"]        = "显示噬欲时刻容量预览(恶魔之怒条)"
    L["show_fury_moc_preview_desc"]   = "当噬欲时刻未激活时，在恶魔之怒条的灵魂碎片上显示暗淡的估算值。"
    L["show_consume_preview"]         = "显示吞噬即将获得的怒气"
    L["show_consume_preview_desc"]    = "在施放吞噬期间，在恶魔之怒条上绘制该施法完成后将获得的恶魔之怒值。"
    L["show_soul_immolation_preview"] = "显示献祭获得的恶魔之怒"
    L["show_soul_immolation_preview_desc"] = "献祭增益激活时，在恶魔之怒条上绘制剩余持续时间内还会获得的恶魔之怒值。"
    L["lock_fury_bar"]                = "锁定恶魔之怒条位置"
    L["lock_fury_bar_desc"]           = "禁止拖动恶魔之怒条。"
    L["reset_fury_pos"]               = "重置"
    L["reset_fury_pos_desc"]          = "将恶魔之怒条重置到默认位置(灵魂碎片条下方)。"
    L["fury_label_x_offset"]          = "恶魔之怒标签X偏移"
    L["fury_label_x_offset_desc"]     = "恶魔之怒数值标签相对于条中心的水平偏移。"
    L["fury_label_y_offset"]          = "恶魔之怒标签Y偏移"
    L["fury_label_y_offset_desc"]     = "恶魔之怒数值标签相对于条中心的垂直偏移。"

    L["borders_labels_section"]       = "边框和标签"
    L["border_thickness"]             = "边框粗细"
    L["border_thickness_desc"]        = "两个条的外边框粗细(像素)。"

    L["colors_section"]               = "颜色"
    L["colors_shared_section"]        = "颜色 - 通用"
    L["colors_soul_section"]          = "颜色 - 灵魂碎片条"
    L["colors_fury_section"]          = "颜色 - 恶魔之怒条"
    L["color_bg"]                     = "背景"
    L["color_bg_desc"]                = "框架背景颜色(两个条)。"
    L["color_edge"]                   = "外边框"
    L["color_edge_desc"]              = "1像素外边框颜色(两个条)。"
    L["color_growth_build"]           = "成长条(构筑阶值)"
    L["color_growth_build_desc"]      = "充能虚空变形时成长条的填充颜色。"
    L["color_threshold_build"]        = "阈值刻度线(构筑阶值)"
    L["color_threshold_build_desc"]   = "在50层虚空变形层数处绘制的垂直刻度线。"
    L["color_beyond_build"]           = "超额区域(构筑阶值)"
    L["color_beyond_build_desc"]      = "构筑阶值超额区域的暗淡背景。"
    L["color_growth_vm"]              = "成长条(虚空变形阶值)"
    L["color_growth_vm_desc"]         = "充能坍缩之星时成长条的填充颜色。"
    L["color_threshold_vm"]           = "阈值刻度线(虚空变形阶值)"
    L["color_threshold_vm_desc"]      = "在30层坍缩之星层数处绘制的垂直刻度线。"
    L["color_beyond_vm"]              = "超额区域(虚空变形阶值)"
    L["color_beyond_vm_desc"]         = "虚空变形阶值超额区域的暗淡背景。"
    L["color_sf_base"]                = "灵魂碎片(噬欲时刻未激活)"
    L["color_sf_base_desc"]           = "噬欲时刻未激活时灵魂碎片条的颜色(也影响预览)。"
    L["color_sf_moc"]                 = "灵魂碎片(噬欲时刻激活)"
    L["color_sf_moc_desc"]            = "噬欲时刻激活时灵魂碎片条的颜色。"
    L["color_moc_rail_fill"]          = "噬欲时刻持续时间条(填充)"
    L["color_moc_rail_fill_desc"]     = "噬欲时刻持续时间子条的填充颜色。"
    L["color_moc_rail_track"]         = "噬欲时刻持续时间条(轨道)"
    L["color_moc_rail_track_desc"]    = "噬欲时刻持续时间子条的轨道颜色。"
    L["color_number_label"]           = "成长数字文本"
    L["color_number_label_desc"]      = "成长/坍缩之星计数器标签的文本颜色。"
    L["color_sf_number_label"]        = "灵魂碎片数字文本"
    L["color_sf_number_label_desc"]   = "灵魂碎片计数的文本颜色。"
    L["color_fury_fill"]              = "当前恶魔之怒填充"
    L["color_fury_fill_desc"]         = "显示当前恶魔之怒的主填充值。"
    L["color_fury_consume"]           = "吞噬即将获得的恶魔之怒"
    L["color_fury_consume_desc"]      = "在施放吞噬期间显示的恶魔之怒预估值，表示该施法完成后将获得的恶魔之怒。"
    L["color_fury_soul_immolation"]   = "献祭即将获得恶魔之怒"
    L["color_fury_soul_immolation_desc"] = "献祭增益激活期间显示的恶魔之怒预估值，表示剩余持续时间内还会获得的恶魔之怒。"
    L["color_fury_flat"]              = "镰刀之拥固定值"
    L["color_fury_flat_desc"]         = "收割的10点固定恶魔之怒增益值。"
    L["color_fury_soul"]              = "灵魂投影"
    L["color_fury_soul_desc"]         = "收割的灵魂碎片和恶魔之怒增益值(4恶魔之怒/灵魂)。"
    L["color_fury_tick"]              = "100恶魔之怒刻度线"
    L["color_fury_tick_desc"]         = "虚空射线消耗阈值处的垂直刻度线。"
    L["color_fury_label"]             = "恶魔之怒数值文本"
    L["color_fury_label_desc"]        = "居中恶魔之怒数值的颜色。"
    L["reset_colors"]                 = "重置为默认值"
    L["reset_colors_desc"]            = "将以上所有颜色重置为原始值。"

    L["cdm_section"]                  = "CDM追踪"
    L["cdm_add"]                      = "添加到CDM"
    L["cdm_add_desc"]                 = "将坍缩之星、虚空变形和噬欲时刻添加到CDM追踪增益(重载UI)。"
    L["cdm_remove"]                   = "从CDM移除"
    L["cdm_remove_desc"]              = "将追踪的法术移回CDM隐藏(重载UI)。"
    L["cdm_restore"]                  = "恢复CDM快照"
    L["cdm_restore_desc"]             = "将CDM恢复到Reaper修改前的快照(重载UI)。"

    L["diagnostics_section"]          = "调试"
    L["diag_dump_state"]              = "输出状态"
    L["diag_dump_state_desc"]         = "将插件的完整当前状态输出到聊天框。"
    L["diag_dump_cdm"]                = "输出CDM框架"
    L["diag_dump_cdm_desc"]           = "将每个CDM框架的状态输出到聊天框。"

    L["slash_desc"]                   = "打开Reaper设置面板。"

    L["cdm_dialog_text"]              = "Reaper需要以下法术在冷却管理器中：\n\n%s\n\n自动添加它们？这将重载您的UI。"
    L["cdm_dialog_accept"]            = "添加到CDM"
    L["cdm_dialog_cancel"]            = "稍后"

    L["msg_cdm_combat"]               = "战斗中无法修改CDM，请离开战斗后重试。"
    L["msg_cdm_nothing"]              = "无需更改。"
    L["msg_cdm_missing"]              = "冷却管理器设置缺失。"
    L["msg_cdm_no_provider"]          = "CDM数据提供者缺少冷却管理器分类。"
    L["msg_cdm_setup"]                = "设置：移动%d个法术到CDM追踪增益"
    L["msg_cdm_unsetup"]              = "取消设置：移动%d个法术从CDM移出"
    L["msg_cdm_reload"]               = "%s，正在重载UI..."
    L["msg_cdm_not_found"]            = "在CDM的已知冷却中找不到%s。"
    L["msg_cdm_already"]              = "%s(cdID=%d)已在%s中。"
    L["msg_cdm_queued"]               = "已排队%s(cdID=%d)：%s -> %s"
    L["msg_cdm_no_snapshot"]          = "没有存储CDM快照。无需恢复。"
    L["msg_cdm_restoring"]            = "正在恢复CDM布局快照，重载UI..."
    L["msg_cdm_setlayout_missing"]    = "C_CooldownViewer.SetLayoutData缺失。"
    L["msg_settings_unavailable"]     = "设置面板暂不可用。"
    L["msg_font_fallback"]            = "字体'%s'未找到，已回退到%s"

    L["phase_build"]                  = "构筑阶值"
    L["phase_vm"]                     = "虚空变形阶值"
    L["ability_vm"]                   = "虚空变形"
    L["ability_cs"]                   = "坍缩之星"
    L["ability_moc"]                  = "噬欲时刻"
    L["ability_sf"]                   = "灵魂碎片"

    L["row_soul_bar_position"]        = "灵魂碎片条位置"
    L["row_fury_bar_position"]        = "恶魔之怒条位置"
    L["row_all_colors"]               = "所有颜色"
    L["row_tracked_spells"]           = "追踪法术"
    L["row_diagnostics"]              = "诊断"

    L["choose"]                       = "选择..."
elseif locale == "zhTW" then
    L["debug_logging"]                = "除錯日誌"
    L["debug_logging_desc"]           = "將狀態變化(崩陷之星/靈魂裂片/虛無惡魔化身/渴望之刻/階段)輸出到聊天框。"

    L["soul_bar_section"]             = "靈魂碎片條"
    L["show_soul_bar"]                = "顯示靈魂碎片條"
    L["show_soul_bar_desc"]           = "主條，追蹤虛無惡魔化身/崩陷之星層數和靈魂碎片，顯示下一個階段技能需要多少層。"
    L["bar_width"]                    = "條寬度"
    L["bar_width_desc"]               = "靈魂碎片條寬度(像素)。"
    L["bar_height"]                   = "條高度"
    L["bar_height_desc"]              = "靈魂碎片條高度(像素)。"
    L["font_size"]                    = "字體大小"
    L["font_size_desc"]               = "成長層數和靈魂碎片數字標籤的像素大小。"
    L["font"]                         = "字體"
    L["font_desc"]                    = "兩個條上所有數字標籤的字體。"
    L["lock_soul_bar"]                = "鎖定靈魂碎片條位置"
    L["lock_soul_bar_desc"]           = "禁止拖曳靈魂碎片條。"
    L["show_moc_preview"]             = "顯示渴望之刻容量預覽"
    L["show_moc_preview_desc"]        = "當渴望之刻未啟動時，在靈魂碎片區域顯示暗淡的容量估算。"
    L["show_cs_counter"]              = "顯示崩陷之星施法計數"
    L["show_cs_counter_desc"]         = "在靈魂碎片條右側顯示崩陷之星施法次數(x0、x1...)。UI載入期間計數持續，重載時重置。"
    L["reset_soul_pos"]               = "重置"
    L["reset_soul_pos_desc"]          = "將靈魂碎片條重置到預設居中位置。"
    L["soul_label_gap"]               = "靈魂標籤間距"
    L["soul_label_gap_desc"]          = "閾值刻度線與成長/靈魂碎片標籤的水平間距(也應用於崩陷之星計數偏移)。"
    L["soul_label_y_offset"]          = "靈魂標籤Y偏移"
    L["soul_label_y_offset_desc"]     = "成長、靈魂碎片和崩陷之星計數標籤的垂直偏移。"

    L["fury_bar_section"]             = "魔怒條"
    L["show_fury_bar"]                = "顯示魔怒條"
    L["show_fury_bar_desc"]           = "副條，顯示目前魔怒以及收割對虛無射線閾值(100)的預計增益。在虛無惡魔化身階段投影值自動隱藏。"
    L["fury_width_desc"]              = "魔怒條寬度(像素)。"
    L["fury_height_desc"]             = "魔怒條高度(像素)。"
    L["fury_font_size"]               = "魔怒數值字體大小"
    L["fury_font_size_desc"]          = "居中魔怒數值的像素大小。"
    L["show_fury_moc_preview"]        = "顯示渴望之刻容量預覽(魔怒條)"
    L["show_fury_moc_preview_desc"]   = "當渴望之刻未啟動時，在魔怒條的靈魂投影上顯示暗淡的容量估算。"
    L["show_consume_preview"]         = "顯示吞噬即將到來的魔怒"
    L["show_consume_preview_desc"]    = "在施放吞噬期間，在魔怒條上繪製該施法完成後將獲得的魔怒值。"
    L["show_soul_immolation_preview"] = "顯示獻祭光環即將到來的魔怒"
    L["show_soul_immolation_preview_desc"] = "獻祭光環增益啟動時，在魔怒條上繪製剩餘持續時間內還會獲得的魔怒值。"
    L["lock_fury_bar"]                = "鎖定魔怒條位置"
    L["lock_fury_bar_desc"]           = "禁止拖曳魔怒條。"
    L["reset_fury_pos"]               = "重置"
    L["reset_fury_pos_desc"]          = "將魔怒條重置到預設位置(靈魂碎片條下方)。"
    L["fury_label_x_offset"]          = "魔怒標籤X偏移"
    L["fury_label_x_offset_desc"]     = "魔怒數值標籤相對於條中心的水平偏移。"
    L["fury_label_y_offset"]          = "魔怒標籤Y偏移"
    L["fury_label_y_offset_desc"]     = "魔怒數值標籤相對於條中心的垂直偏移。"

    L["borders_labels_section"]       = "邊框和標籤"
    L["border_thickness"]             = "邊框粗細"
    L["border_thickness_desc"]        = "兩個條的外邊框粗細(像素)。"

    L["colors_section"]               = "顏色"
    L["colors_shared_section"]        = "顏色 - 通用"
    L["colors_soul_section"]          = "顏色 - 靈魂碎片條"
    L["colors_fury_section"]          = "顏色 - 魔怒條"
    L["color_bg"]                     = "背景"
    L["color_bg_desc"]                = "框架背景顏色(兩個條)。"
    L["color_edge"]                   = "外邊框"
    L["color_edge_desc"]              = "1像素外邊框顏色(兩個條)。"
    L["color_growth_build"]           = "成長條(構築階段)"
    L["color_growth_build_desc"]      = "充能虛無惡魔化身時成長條的填充顏色。"
    L["color_threshold_build"]        = "閾值刻度線(構築階段)"
    L["color_threshold_build_desc"]   = "在50層虛無惡魔化身層數處繪製的垂直刻度線。"
    L["color_beyond_build"]           = "超額區域(構築階段)"
    L["color_beyond_build_desc"]      = "構築階段超額區域的暗淡背景。"
    L["color_growth_vm"]              = "成長條(虛無惡魔化身階段)"
    L["color_growth_vm_desc"]         = "充能崩陷之星時成長條的填充顏色。"
    L["color_threshold_vm"]           = "閾值刻度線(虛無惡魔化身階段)"
    L["color_threshold_vm_desc"]      = "在30層崩陷之星層數處繪製的垂直刻度線。"
    L["color_beyond_vm"]              = "超額區域(虛無惡魔化身階段)"
    L["color_beyond_vm_desc"]         = "虛無惡魔化身階段超額區域的暗淡背景。"
    L["color_sf_base"]                = "靈魂碎片(渴望之刻未啟動)"
    L["color_sf_base_desc"]           = "渴望之刻未啟動時靈魂碎片條的顏色(也影響預覽)。"
    L["color_sf_moc"]                 = "靈魂碎片(渴望之刻啟動)"
    L["color_sf_moc_desc"]            = "渴望之刻啟動時靈魂碎片條的顏色。"
    L["color_moc_rail_fill"]          = "渴望之刻持續時間條(填充)"
    L["color_moc_rail_fill_desc"]     = "渴望之刻持續時間子條的填充顏色。"
    L["color_moc_rail_track"]         = "渴望之刻持續時間條(軌道)"
    L["color_moc_rail_track_desc"]    = "渴望之刻持續時間子條的軌道顏色。"
    L["color_number_label"]           = "成長數字文字"
    L["color_number_label_desc"]      = "成長/崩陷之星計數器標籤的文字顏色。"
    L["color_sf_number_label"]        = "靈魂碎片數字文字"
    L["color_sf_number_label_desc"]   = "靈魂碎片計數的文字顏色。"
    L["color_fury_fill"]              = "目前魔怒填充"
    L["color_fury_fill_desc"]         = "顯示目前魔怒的主填充值。"
    L["color_fury_consume"]           = "吞噬即將到來魔怒"
    L["color_fury_consume_desc"]      = "在施放吞噬期間顯示的魔怒預覽值，表示該施法完成後將獲得的魔怒。"
    L["color_fury_soul_immolation"]   = "獻祭光環即將到來魔怒"
    L["color_fury_soul_immolation_desc"] = "獻祭光環增益啟動期間顯示的魔怒預覽值，表示剩餘持續時間內還會獲得的魔怒。"
    L["color_fury_flat"]              = "鐮刀之擁固定值"
    L["color_fury_flat_desc"]         = "收割的10點固定魔怒增益值。"
    L["color_fury_soul"]              = "靈魂投影"
    L["color_fury_soul_desc"]         = "收割的每靈魂魔怒增益值(4魔怒/靈魂)。"
    L["color_fury_tick"]              = "100魔怒刻度線"
    L["color_fury_tick_desc"]         = "虛無射線消耗閾值處的垂直刻度線。"
    L["color_fury_label"]             = "魔怒數值文字"
    L["color_fury_label_desc"]        = "居中魔怒數值的顏色。"
    L["reset_colors"]                 = "重設為預設值"
    L["reset_colors_desc"]            = "將以上所有顏色重設為原始值。"

    L["cdm_section"]                  = "CDM追蹤"
    L["cdm_add"]                      = "添加到CDM"
    L["cdm_add_desc"]                 = "將崩陷之星、虛無惡魔化身和渴望之刻添加到CDM追蹤增益(重載UI)。"
    L["cdm_remove"]                   = "從CDM移除"
    L["cdm_remove_desc"]              = "將追蹤的法術移回CDM隱藏(重載UI)。"
    L["cdm_restore"]                  = "恢復CDM快照"
    L["cdm_restore_desc"]             = "將CDM恢復到Reaper修改前的快照(重載UI)。"

    L["diagnostics_section"]          = "除錯"
    L["diag_dump_state"]              = "輸出狀態"
    L["diag_dump_state_desc"]         = "將插件的完整目前狀態輸出到聊天框。"
    L["diag_dump_cdm"]                = "輸出CDM框架"
    L["diag_dump_cdm_desc"]           = "將每個CDM框架的狀態輸出到聊天框。"

    L["slash_desc"]                   = "打開Reaper設定面板。"

    L["cdm_dialog_text"]              = "Reaper需要以下法術在冷卻管理器中：\n\n%s\n\n自動添加它們？這將重載您的UI。"
    L["cdm_dialog_accept"]            = "添加到CDM"
    L["cdm_dialog_cancel"]            = "稍後"

    L["msg_cdm_combat"]               = "戰鬥中無法修改CDM，請離開戰鬥後重試。"
    L["msg_cdm_nothing"]              = "無需更改。"
    L["msg_cdm_missing"]              = "技能監控缺失。"
    L["msg_cdm_no_provider"]          = "CDM資料提供者缺少技能監控選項。"
    L["msg_cdm_setup"]                = "設定：移動%d個法術到CDM追蹤增益"
    L["msg_cdm_unsetup"]              = "取消設定：移動%d個法術從CDM移出"
    L["msg_cdm_reload"]               = "%s，正在重載UI..."
    L["msg_cdm_not_found"]            = "在CDM的已知冷卻中找不到%s。"
    L["msg_cdm_already"]              = "%s(cdID=%d)已在%s中。"
    L["msg_cdm_queued"]               = "已排隊%s(cdID=%d)：%s -> %s"
    L["msg_cdm_no_snapshot"]          = "沒有儲存CDM快照。無需恢復。"
    L["msg_cdm_restoring"]            = "正在恢復CDM佈局快照，重載UI..."
    L["msg_cdm_setlayout_missing"]    = "C_CooldownViewer.SetLayoutData缺失。"
    L["msg_settings_unavailable"]     = "設定面板暫不可用。"
    L["msg_font_fallback"]            = "字體'%s'未找到，已回退到%s"

    L["phase_build"]                  = "構築階段"
    L["phase_vm"]                     = "虛無惡魔化身階段"
    L["ability_vm"]                   = "虛無惡魔化身"
    L["ability_cs"]                   = "崩陷之星"
    L["ability_moc"]                  = "渴望之刻"
    L["ability_sf"]                   = "靈魂碎片"

    L["row_soul_bar_position"]        = "靈魂碎片條位置"
    L["row_fury_bar_position"]        = "魔怒條位置"
    L["row_all_colors"]               = "所有顏色"
    L["row_tracked_spells"]           = "追蹤法術"
    L["row_diagnostics"]              = "診斷"

    L["choose"]                       = "選擇..."
end

ns.L = L

local CreateFrame = CreateFrame
local UIParent = UIParent
local pcall = pcall
local C_UnitAuras = C_UnitAuras
local C_CooldownViewer = C_CooldownViewer
local C_SpellBook = C_SpellBook
local UnitClass = UnitClass
local UnitAffectingCombat = UnitAffectingCombat
local UnitPower = UnitPower
local C_SpecializationInfo = C_SpecializationInfo
local GetTime = GetTime

local issecretvalue = _G.issecretvalue or function() return false end

local CS_SPELLID       = 1227702  -- Collapsing Star stacking buff
local VM_FORM_SPELLID  = 1217607  -- Void Metamorphosis form buff (phase indicator)
local VM_STACK_SPELLID = 1225789  -- Void Metamorphosis stacking buff

local SF_SPELLIDS = { 1245577, 1245584, 203981, 210788 }
local SF_SPELLID_SET = {}
for _, id in ipairs(SF_SPELLIDS) do SF_SPELLID_SET[id] = true end

local MOC_SPELLIDS = { 1238495, 1238488 }  -- buff, talent
local MOC_SPELLID_SET = {}
for _, id in ipairs(MOC_SPELLIDS) do MOC_SPELLID_SET[id] = true end

local CS_THRESHOLD  = 30   -- CS cast trigger (talent.collapsing_star effectN(1))
local CS_AURA_MAX   = 40   -- CS stacking buff hard cap (spell data 1227702)
local VM_THRESHOLD  = 50   -- VM cast trigger / stack buff cap (35 with Soul Glutton)
local REAP_CAP_BASE = 4    -- souls Reap consumes without MoC
local REAP_CAP_MOC  = 10   -- souls Reap consumes with MoC up

-- Per-stack pixel width is variable per phase so each phase fills the
-- container without reflow. Growth bar uses the aura's HARD CAP (not the
-- threshold) as its SetValue max so overflow past the threshold tick is
-- visible. Initialized in RecomputeDerived once DB-saved sizing loads.
local CONTAINER_W   = 360
local CONTAINER_H   = 22
local PX_PER_STACK_VM
local PX_PER_STACK_BUILD

local DEFAULT_WIDTH    = 360
local DEFAULT_HEIGHT   = 22
local DEFAULT_FONT     = 13
local DEFAULT_LOCKED   = false

local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)

local STOCK_FONTS = {
    { key = "Arial Narrow",  path = "Fonts\\ARIALN.TTF"   },
    { key = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
    { key = "Morpheus",      path = "Fonts\\MORPHEUS.TTF" },
    { key = "Skurri",        path = "Fonts\\SKURRI.TTF"   },
}
local DEFAULT_FONT_KEY  = "Friz Quadrata"
local DEFAULT_FONT_PATH = "Fonts\\FRIZQT__.TTF"

local LEGACY_FONT_KEYS = {
    ARIALN   = "Arial Narrow",
    FRIZQT   = "Friz Quadrata",
    MORPHEUS = "Morpheus",
    SKURRI   = "Skurri",
}

local function FontList()
    if LSM then return LSM:List("font") end
    local list = {}
    for _, f in ipairs(STOCK_FONTS) do list[#list + 1] = f.key end
    return list
end

local function FontPath(key)
    if LSM then
        local p = LSM:Fetch("font", key)
        if p then return p end
    end
    for _, f in ipairs(STOCK_FONTS) do
        if f.key == key then return f.path end
    end
    return DEFAULT_FONT_PATH
end

local DDH_CLASS_ID   = 12
local DDH_SPEC_INDEX = 3

-- Phase color = the spell you're charging toward. Build phase charges
-- Void Metamorphosis (violet); VM phase charges Collapsing Star (cyan).
local BAR_TEXTURE       = "Interface\\BUTTONS\\WHITE8X8"
local NUMBER_FONT       = "Fonts\\ARIALN.TTF"
local NUMBER_FONT_SIZE  = 13

-- Bump whenever DEFAULT_COLORS changes so existing DBs pick up the new
-- palette instead of holding onto the keys they cached on a prior load.
local COLOR_VERSION = 9

-- Palette organized by information hierarchy:
--   primary (current souls / current fury)      -- vivid, saturated
--   secondary (threshold ticks, MoC duration)   -- bright accents
--   tertiary (projections, previews, beyond bg) -- desaturated, translucent
-- Soul bar leans cool blue (matches the in-game Soul Fragment buff).
-- Fury bar leans cool indigo for the current fill, with a distinct muted
-- teal for the projection so it doesn't read as part of the fury.
local DEFAULT_COLORS = {
    bg             = { 0.05, 0.04, 0.08, 0.90 },
    edge           = { 0.02, 0.02, 0.04, 1.00 },

    -- Soul bar. Growth stays blue both phases (darker in VM).
    -- Souls always gold, slightly brighter with MoC empowerment.
    -- Past-threshold backdrop matches the container bg so the SF region
    -- doesn't get a phase-tinted zone behind it.
    growthBuild    = { 0.30, 0.46, 0.88, 1.00 },
    beyondBuild    = { 0.05, 0.04, 0.08, 0.90 },
    growthVM       = { 0.18, 0.30, 0.62, 1.00 },
    beyondVM       = { 0.05, 0.04, 0.08, 0.90 },
    sfBase         = { 0.92, 0.62, 0.22, 1.00 },
    sfMoc          = { 1.00, 0.76, 0.32, 1.00 },
    mocRailFill    = { 1.00, 0.88, 0.55, 1.00 },
    mocRailTrack   = { 0.28, 0.16, 0.06, 0.80 },
    numberLabel    = { 0.98, 0.95, 0.88, 1.00 },
    sfNumberLabel  = { 1.00, 0.86, 0.52, 1.00 },

    -- Unified threshold / VR tick across both bars. Reads as a neutral
    -- reference marker regardless of which phase color sits behind it.
    thresholdBuild = { 0.96, 0.92, 0.78, 0.90 },
    thresholdVM    = { 0.96, 0.92, 0.78, 0.90 },
    furyTick       = { 0.96, 0.92, 0.78, 0.90 },

    -- Fury bar. Projection segments sit in the indigo family (same as
    -- the fill) but lighter and translucent so they read as a softer
    -- extension of the current fury, not as a separate concept.
    furyFill       = { 0.32, 0.28, 0.62, 0.95 },
    furyConsume    = { 0.45, 0.75, 0.95, 0.80 },
    furySoulImmolation = { 0.95, 0.50, 0.30, 0.80 },
    furyFlat       = { 0.58, 0.50, 0.82, 0.45 },
    furySoul       = { 0.68, 0.62, 0.90, 0.32 },
    furyLabel      = { 0.98, 0.95, 0.88, 1.00 },
}

local function C(key)
    local col = ReapMeterDB and ReapMeterDB.colors and ReapMeterDB.colors[key]
                or DEFAULT_COLORS[key]
    return col[1], col[2], col[3], col[4] or 1
end

local function CopyColor(c)
    return { c[1], c[2], c[3], c[4] or 1 }
end

local MOC_PREVIEW_ALPHA      = 0.30
local FURY_PREVIEW_ALPHA     = 0.18

local CS_CAST_SPELL_SET     = {
    [1221167] = true,  -- talent
    [1221150] = true,  -- underlying cast
}
local csCastCount = 0

-- MoC duration: thin sub-rail at the bottom of the SF region. Manual
-- countdown against the known 8s buff length because SetTimerDuration
-- can't accept secret DurationObjects from tainted code.
local MOC_DURATION_SEC          = 8     -- spell data 1238495, sc_spell_data.inc
local MOC_RAIL_HEIGHT           = 3     -- recomputed in RecomputeDerived

local CDM_VIEWERS = {
    "EssentialCooldownViewer",
    "UtilityCooldownViewer",
    "BuffBarCooldownViewer",
    "BuffIconCooldownViewer",
}

local VOID_RAY_SPELLID  = 473728
local REAP_SPELLID      = 1226019
local ERADICATE_SPELLID = 1225826  -- replaces Reap when eradicate buff up
local CULL_SPELLID      = 1245453  -- replaces Reap inside VM
local CONSUME_SPELLID   = 473662   -- 2s cast, out of VM
local DEVOUR_SPELLID    = 1217610  -- 1.5s cast, in VM (replaces Consume)
-- Devourer's Bite talent gate. Keep a short candidate set because spellbook
-- entries can differ across builds/ranks; aura-presence fallback below keeps
-- the tracker functional if none of these IDs resolve in a given client.
local DEVOURERS_BITE_TALENT_SPELLIDS = {
    1223628, -- consume_soul energize hook used by the talent package
}

-- Reap fury math: SimC spells 1261679 (Scythes Embrace cast bonus, 10 fury)
-- and 1223628 (Consume Soul per-soul energize, 4 fury/soul for Devourer).
local SCYTHES_EMBRACE_SPELLID = 1246558
local REAP_CAST_FURY          = 10
local REAP_SOUL_FURY          = 4
local VOID_RAY_COST           = 100
local FURY_POWER_TYPE         = (Enum and Enum.PowerType and Enum.PowerType.Fury) or 17

-- Consume/Devour energize: SimC spells 1261710 (consume_energize, 8 fury) and
-- 1288123 (devour_energize, 16 fury).
local CONSUME_CAST_FURY        = 8
local DEVOUR_CAST_FURY         = 16
local CONSUME_PREVIEW_MAX_FURY = DEVOUR_CAST_FURY

-- Per-tick energize is spell 1242475. Undying Embers can re-trigger the DoT
-- on the last tick but it's a percent roll, too unreliable to predict.
local SOUL_IMMOLATION = {
    spellID     = 1241937,
    duration    = 5,
    ticks       = 6,  -- tick_zero through tick_5
    furyPerTick = 5,
    totalFury   = 30,
}

local FURY_DEFAULT_WIDTH  = 360
local FURY_DEFAULT_HEIGHT = 14

-- WoW dispatches the SF decrement and the growth-bar increment as separate
-- aura updates; without a brief hold the 100 ms poll can catch the gap and
-- show a transient dip after a consume cast.
local CONSUME_PAUSE_SEC = 0.25

local frame
local furyFrame
local biteFrame
local debugOn = false  -- toggle with "/rm on" / "/rm off"

local function dbg(fmt, ...)
    if not debugOn then return end
    print(("|cff88ddff[RM]|r " .. fmt):format(...))
end

local function info(fmt, ...)
    print(("|cff88ddff[ReapMeter]|r " .. fmt):format(...))
end

local function warn(fmt, ...)
    print(("|cffffcc00[ReapMeter]|r " .. fmt):format(...))
end

-- issecretvalue first so == / truthiness never hits a secret.
local function secretSafeStr(v)
    if issecretvalue(v) then return "SECRET" end
    if v == nil then return "nil" end
    return tostring(v)
end

local function classify(v)
    if issecretvalue(v) then return "secret" end
    if v == nil then return "nil" end
    return "plain"
end

local function fmtState(kind, plainVal)
    if kind == "plain" then return tostring(plainVal) end
    return kind == "secret" and "SECRET" or "nil"
end

-- ============================================================
-- Data: CS, VM stack, VM form via direct aura lookup. All NeverSecret.
-- ============================================================

local function ReadAuraApplications(spellID)
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
    if not ok or not aura then return nil end
    return aura.applications
end

local function ReadCSApplications() return ReadAuraApplications(CS_SPELLID) end
local function ReadVMStacks()       return ReadAuraApplications(VM_STACK_SPELLID) end

local function IsInVMPhase()
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, VM_FORM_SPELLID)
    return ok and aura ~= nil
end

local function ReadDevourersBiteAura()
    if not AuraUtil or not AuraUtil.ForEachAura then return nil end
    local found
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function(aura)
        if aura and aura.name == "Devourer's Bite" then
            found = aura
            return true
        end
    end, true)
    return found
end

-- ============================================================
-- CDM piggyback: shared frame matching
-- ============================================================

local function CDMInfoMatchesSet(info, spellIdSet)
    if not info then return false end
    if spellIdSet[info.spellID]
       or spellIdSet[info.overrideSpellID]
       or spellIdSet[info.overrideTooltipSpellID] then
        return true
    end
    if info.linkedSpellIDs then
        for _, id in ipairs(info.linkedSpellIDs) do
            if spellIdSet[id] then return true end
        end
    end
    return false
end

local function CDMFrameMatchesSpellSet(cdmFrame, spellIdSet)
    if not cdmFrame.GetCooldownID or not C_CooldownViewer then return false end
    local ok, cdID = pcall(cdmFrame.GetCooldownID, cdmFrame)
    if not ok or not cdID then return false end
    local ok2, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cdID)
    if not ok2 then return false end
    return CDMInfoMatchesSet(info, spellIdSet)
end

local function FindCDMFrameForSpellSet(cached, spellIdSet, label)
    if cached and CDMFrameMatchesSpellSet(cached, spellIdSet) then
        return cached
    end
    for _, viewerName in ipairs(CDM_VIEWERS) do
        local viewer = _G[viewerName]
        if viewer and viewer.itemFramePool then
            for itemFrame in viewer.itemFramePool:EnumerateActive() do
                if CDMFrameMatchesSpellSet(itemFrame, spellIdSet) then
                    dbg("acquired %s CDM frame in %s", label, viewerName)
                    return itemFrame
                end
            end
        end
    end
    return nil
end

-- CDM piggyback: aura data read off the matching CDM itemFrame.
-- Field reads only - calling Blizzard frame methods here taints CDM's
-- internal secret-aware code. MoC's spellId is secret in combat, so CDM
-- tracking is required to identify it via auraInstanceID.
local cdmSFFrame, cdmMoCFrame

local function FindSFCDMFrame()
    cdmSFFrame = FindCDMFrameForSpellSet(cdmSFFrame, SF_SPELLID_SET, "SF")
    return cdmSFFrame
end

local function FindMoCCDMFrame()
    cdmMoCFrame = FindCDMFrameForSpellSet(cdmMoCFrame, MOC_SPELLID_SET, "MoC")
    return cdmMoCFrame
end

local function ReadCDMAuraData(findFn)
    local cdm = findFn()
    if not cdm then return nil end
    local iid = cdm.auraInstanceID
    if issecretvalue(iid) or not iid then return nil end
    local ok, data = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", iid)
    return ok and data or nil
end

local function ReadSFStackFromCDM()
    local data = ReadCDMAuraData(FindSFCDMFrame)
    return data and data.applications
end

local function ReadMoCActive()
    return ReadCDMAuraData(FindMoCCDMFrame) ~= nil
end

-- The interpolation arg is NeverSecret; the value arg accepts secrets.
local SB_SMOOTH = (Enum and Enum.StatusBarInterpolation
                   and Enum.StatusBarInterpolation.ExponentialEaseOut) or 1

-- `_lastNum` must stay plain; storing a secret poisons the next `==`
-- compare. Widget SetValue/SetFormattedText accept secret numbers natively.
local function ApplyToBar(bar, value)
    if issecretvalue(value) then
        bar._lastNum = nil
        bar:SetValue(value, SB_SMOOTH)
        return
    end
    local v = (type(value) == "number") and value or 0
    if bar._lastNum == v then return end
    bar._lastNum = v
    bar:SetValue(v, SB_SMOOTH)
end

local function SetBarLabel(label, value)
    if issecretvalue(value) then
        label._lastNum = nil
        label:SetFormattedText("%d", value)
        return
    end
    if label._lastNum == value then return end
    label._lastNum = value
    if type(value) == "number" then
        label:SetFormattedText("%d", value)
    else
        label:SetText("")
    end
end

local lastMoCActive   -- nil at boot, true/false thereafter
local lastVMPhase     -- nil at boot, true/false thereafter
local lastFuryMax     -- tracked so layout rescales on talent changes
local pauseUntil = 0  -- GetTime() value; visual updates suppressed until then
local mocStartTime = 0  -- GetTime() at the moment MoC most recently procced
local lastCSKind, lastCSPlain = "nil", nil
local lastSFKind, lastSFPlain = "nil", nil
local lastVMKind, lastVMPlain = "nil", nil

local function logIfChanged(label, lastKind, lastPlain, curr)
    local kind = classify(curr)
    local changed
    if kind ~= lastKind then
        changed = true
    elseif kind == "plain" then
        changed = (lastPlain ~= curr)
    else
        changed = false
    end
    if changed then
        dbg("%s: %s -> %s", label, fmtState(lastKind, lastPlain), fmtState(kind, curr))
    end
    return kind, (kind == "plain") and curr or nil
end

local currentPxPerStack  -- initialized in RecomputeDerived; set per phase by ApplyPhaseMode

local function SetCSCount(n)
    csCastCount = n
    if frame and frame.csCounterLabel then
        frame.csCounterLabel:SetFormattedText("x%d", n)
    end
end

local function LayoutFlag(key, default)
    local lay = ReapMeterDB and ReapMeterDB.layout
    if lay == nil or lay[key] == nil then return default end
    return lay[key] ~= false
end
local function ShowMoCPreviewPref()      return LayoutFlag("showMocPreview",     true) end
local function ShowFuryBarPref()         return LayoutFlag("showFuryBar",        true) end
local function ShowFuryMocPreviewPref()  return LayoutFlag("showFuryMocPreview", false) end
local function ShowSoulBarPref()         return LayoutFlag("showSoulBar",        true) end
local function ShowConsumePreviewPref()  return LayoutFlag("showConsumePreview", true) end
local function ShowSoulImmolationPreviewPref() return LayoutFlag("showSoulImmolationPreview", true) end

local function GetPlayerFuryMax()
    local max = UnitPowerMax("player", FURY_POWER_TYPE)
    if type(max) ~= "number" or issecretvalue(max) or max <= 0 then
        return 120
    end
    return max
end

local ApplyFurySoulCap
local ApplyFuryColors
local ApplyFuryLayout
local ApplyFuryLabelOffset
local ApplySoulLabelOffsets
local UpdateFuryVisibility
local RecomputeDerived
local UpdateBiteCircles

local function IsTalentKnown(spellID)
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, spellID)
        if ok and known then return true end
    end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID)
        if ok and known then return true end
    end
    return false
end

local scythesEmbraceKnown = false
local function RefreshScythesEmbrace()
    -- Persistent aura 1246558 is the same gate SimC's Reap tooltip uses
    -- (`$?a1246558`); short-circuits the spellbook lookups when up.
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, SCYTHES_EMBRACE_SPELLID)
    if ok and not issecretvalue(aura) and aura ~= nil then
        scythesEmbraceKnown = true
        return
    end
    scythesEmbraceKnown = IsTalentKnown(SCYTHES_EMBRACE_SPELLID)
end

local activeConsumeFury = 0
local soulImmolationEnd = 0  -- GetTime() value when the SI buff is expected to drop
local devourersBiteKnown = false

local function RefreshDevourersBiteKnown()
    devourersBiteKnown = false
    for _, sid in ipairs(DEVOURERS_BITE_TALENT_SPELLIDS) do
        if IsTalentKnown(sid) then
            devourersBiteKnown = true
            return
        end
    end
end

local function GetSoulImmolationFury()
    if soulImmolationEnd <= 0 then return 0 end
    local remaining = soulImmolationEnd - GetTime()
    if remaining <= 0 then return 0 end
    -- Ticks fire at integer-second offsets from cast; ticks still to fire at
    -- time t > now is exactly ceil(remaining).
    return math.ceil(remaining) * SOUL_IMMOLATION.furyPerTick
end

local function ApplySFCap(mocActive)
    if not frame then return end
    local sfBar = frame.sfBar
    local cap = mocActive and REAP_CAP_MOC or REAP_CAP_BASE
    sfBar:SetSize(cap * currentPxPerStack, CONTAINER_H)
    sfBar:SetMinMaxValues(0, cap)
    sfBar:SetStatusBarColor(C(mocActive and "sfMoc" or "sfBase"))

    local preview = frame.mocPreview
    preview:SetSize((REAP_CAP_MOC - REAP_CAP_BASE) * currentPxPerStack, CONTAINER_H)
    preview:SetMinMaxValues(REAP_CAP_BASE, REAP_CAP_MOC)
    preview:SetShown(not mocActive and ShowMoCPreviewPref())

    frame.mocRail:SetShown(mocActive)
end

local function ApplyPhaseMode(inVM)
    if not frame then return end
    local growthBar     = frame.growthBar
    local beyondBg      = frame.beyondBg
    local thresholdLine = frame.thresholdLine

    local growthMax, growthKey, beyondKey, threshKey, growthW, thresholdX
    if inVM then
        currentPxPerStack = PX_PER_STACK_VM
        growthMax  = CS_AURA_MAX
        growthKey  = "growthVM"
        beyondKey  = "beyondVM"
        threshKey  = "thresholdVM"
        growthW    = CS_AURA_MAX  * currentPxPerStack
        thresholdX = CS_THRESHOLD * currentPxPerStack
    else
        currentPxPerStack = PX_PER_STACK_BUILD
        growthMax  = VM_THRESHOLD
        growthKey  = "growthBuild"
        beyondKey  = "beyondBuild"
        threshKey  = "thresholdBuild"
        growthW    = VM_THRESHOLD * currentPxPerStack
        thresholdX = growthW
    end

    growthBar:SetSize(growthW, CONTAINER_H)
    growthBar:SetMinMaxValues(0, growthMax)
    growthBar:SetStatusBarColor(C(growthKey))

    beyondBg:ClearAllPoints()
    beyondBg:SetPoint("TOPLEFT",     frame, "TOPLEFT",     thresholdX, 0)
    beyondBg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    beyondBg:SetColorTexture(C(beyondKey))

    thresholdLine:ClearAllPoints()
    thresholdLine:SetPoint("TOP",    frame, "TOPLEFT",    thresholdX, 0)
    thresholdLine:SetPoint("BOTTOM", frame, "BOTTOMLEFT", thresholdX, 0)
    thresholdLine:SetColorTexture(C(threshKey))

    frame.mocRail:SetSize(REAP_CAP_MOC * currentPxPerStack, MOC_RAIL_HEIGHT)

    ApplySFCap(lastMoCActive == true)
end

local function RefreshSoulGlutton()
    local newThreshold = IsTalentKnown(1247534) and 35 or 50
    if newThreshold == VM_THRESHOLD then return end
    VM_THRESHOLD = newThreshold
    RecomputeDerived()
    if frame and lastVMPhase ~= nil then
        ApplyPhaseMode(lastVMPhase == true)
    end
end

local function UpdateFuryBar(sfStacks)
    if not furyFrame or not furyFrame:IsShown() then return end
    local furyMax = GetPlayerFuryMax()
    if furyMax ~= lastFuryMax then
        lastFuryMax = furyMax
        ApplyFuryLayout()
    end
    local fury = UnitPower("player", FURY_POWER_TYPE)
    local consumeFury = ShowConsumePreviewPref() and activeConsumeFury or 0
    local siFury = ShowSoulImmolationPreviewPref() and GetSoulImmolationFury() or 0
    ApplyToBar(furyFrame.furyFillBar,           fury)
    ApplyToBar(furyFrame.consumePreview,        consumeFury)
    ApplyToBar(furyFrame.soulImmolationPreview, siFury)
    ApplyToBar(furyFrame.flatBar,               scythesEmbraceKnown and REAP_CAST_FURY or 0)
    ApplyToBar(furyFrame.soulFuryBar,           sfStacks)
    ApplyToBar(furyFrame.soulFuryPreview,       sfStacks)
    SetBarLabel(furyFrame.furyLabel,            fury)
end

local function UpdateMeter()
    if not frame then return end

    local mocActive = ReadMoCActive()
    if mocActive ~= lastMoCActive then
        if mocActive then mocStartTime = GetTime() end
        ApplySFCap(mocActive)
        ApplyFurySoulCap(mocActive)
        if lastMoCActive ~= nil then
            dbg("MoC %s -> %s (Reap cap now %d)",
                tostring(lastMoCActive), tostring(mocActive),
                mocActive and REAP_CAP_MOC or REAP_CAP_BASE)
        end
        lastMoCActive = mocActive
    end

    if mocActive then
        local remaining = MOC_DURATION_SEC - (GetTime() - mocStartTime)
        if remaining < 0 then remaining = 0 end
        frame.mocRail:SetValue(remaining)
    end

    local inVM = IsInVMPhase()
    if inVM ~= lastVMPhase then
        ApplyPhaseMode(inVM)
        if lastVMPhase == true and inVM == false then
            SetCSCount(0)
        end
        if lastVMPhase ~= nil then
            dbg("phase %s -> %s",
                lastVMPhase and "VM" or "build",
                inVM and "VM" or "build")
        end
        lastVMPhase = inVM
        UpdateFuryVisibility()
    end

    local csApps   = ReadCSApplications()
    local vmStacks = ReadVMStacks()
    local sfStacks = ReadSFStackFromCDM()

    lastCSKind, lastCSPlain = logIfChanged("CS apps",   lastCSKind, lastCSPlain, csApps)
    lastSFKind, lastSFPlain = logIfChanged("SF stacks", lastSFKind, lastSFPlain, sfStacks)
    lastVMKind, lastVMPlain = logIfChanged("VM stacks", lastVMKind, lastVMPlain, vmStacks)

    if GetTime() < pauseUntil then return end

    -- `inVM and csApps or vmStacks` would truthiness-test csApps, which
    -- errors if CS ever returns a secret. Guard with issecretvalue first
    -- so the short-circuit keeps a potential secret off the `or`.
    local growthValue
    if inVM and (issecretvalue(csApps) or csApps) then
        growthValue = csApps
    else
        growthValue = vmStacks
    end
    ApplyToBar(frame.growthBar, growthValue)
    ApplyToBar(frame.sfBar, sfStacks)
    ApplyToBar(frame.mocPreview, sfStacks)
    SetBarLabel(frame.growthLabel, growthValue)
    SetBarLabel(frame.sfLabel, sfStacks)
    UpdateFuryBar(sfStacks)
    UpdateBiteCircles()
end

local BITE_MAX_CIRCLES = 5
local function CreateBiteTracker()
    if biteFrame then return biteFrame end
    biteFrame = CreateFrame("Frame", "ReapMeterBiteFrame", UIParent)
    biteFrame:SetSize(120, 24)
    biteFrame:SetFrameStrata("MEDIUM")
    biteFrame:SetPoint("TOP", frame, "BOTTOM", 0, -10)
    biteFrame.circles = {}

    for i = 1, BITE_MAX_CIRCLES do
        local holder = CreateFrame("Frame", nil, biteFrame)
        holder:SetSize(20, 20)
        holder:SetPoint("LEFT", biteFrame, "LEFT", (i - 1) * 24, 0)

        local bg = holder:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.08, 0.08, 0.08, 0.85)

        local fill = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
        fill:SetAllPoints()
        fill:SetDrawSwipe(true)
        fill:SetDrawEdge(false)
        fill:SetReverse(true)

        local border = holder:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints()
        border:SetColorTexture(0.7, 0.15, 0.95, 0.95)

        biteFrame.circles[i] = { holder = holder, fill = fill, border = border }
    end

    return biteFrame
end

function UpdateBiteCircles()
    if not biteFrame then return end
    if not devourersBiteKnown then
        biteFrame:Hide()
        return
    end
    biteFrame:Show()
    local aura = ReadDevourersBiteAura()
    local stacks = aura and aura.applications or 0
    local expiration = aura and aura.expirationTime or 0
    local duration = aura and aura.duration or 0
    local start = expiration - duration
    for i, c in ipairs(biteFrame.circles) do
        local active = i <= stacks
        c.holder:SetAlpha(active and 1 or 0.2)
        if active and duration and duration > 0 then
            c.fill:SetCooldown(start, duration)
        else
            c.fill:Clear()
        end
    end
end

-- ============================================================
-- Setup
-- ============================================================

-- Cached on PLAYER_LOGIN/PLAYER_SPECIALIZATION_CHANGED via RefreshSpecCache;
-- per-event check on UNIT_AURA otherwise calls UnitClass + spec API.
local isDDH = false
local function RefreshSpecCache()
    local _, _, classID = UnitClass("player")
    if classID ~= DDH_CLASS_ID then isDDH = false; return end
    local specIndex = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization()
    isDDH = specIndex == DDH_SPEC_INDEX
end

local function IsDDH() return isDDH end

local function ApplySavedPosition()
    if not frame then return end
    frame:ClearAllPoints()
    local pos = ReapMeterDB and ReapMeterDB.framePos
    if type(pos) == "table" and pos.x and pos.y then
        local point = pos.point or "CENTER"
        local relPoint = pos.relativePoint or "CENTER"
        frame:SetPoint(point, UIParent, relPoint, pos.x, pos.y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
    end
end

local function SaveCurrentPosition()
    if not frame or type(ReapMeterDB) ~= "table" then return end
    local point, _, relPoint, x, y = frame:GetPoint(1)
    ReapMeterDB.framePos = {
        point         = point,
        relativePoint = relPoint,
        x             = x,
        y             = y,
    }
end

-- Edge sides are keyed by their first anchor for readability.
local EDGE_SIDES = {
    top    = { "TOPLEFT",    "TOPRIGHT",    nil, 1   },
    bottom = { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1   },
    left   = { "TOPLEFT",    "BOTTOMLEFT",  1,   nil },
    right  = { "TOPRIGHT",   "BOTTOMRIGHT", 1,   nil },
}

local function BuildEdges(overlay, sides)
    local thickness = ReapMeterDB.layout.borderThickness or 1
    local out = {}
    for _, name in ipairs(sides) do
        local spec = EDGE_SIDES[name]
        local t = overlay:CreateTexture(nil, "OVERLAY", nil, 6)
        t:SetPoint(spec[1]); t:SetPoint(spec[2])
        t._rmSetThickness = spec[3] and t.SetWidth or t.SetHeight
        t._rmSetThickness(t, thickness)
        t:SetColorTexture(C("edge"))
        out[#out + 1] = t
    end
    return out
end

local function ApplyBorderThickness()
    local thickness = ReapMeterDB.layout.borderThickness or 1
    if frame then
        for _, t in ipairs(frame.edgeTextures) do t._rmSetThickness(t, thickness) end
    end
    if furyFrame then
        for _, t in ipairs(furyFrame.edgeTextures) do t._rmSetThickness(t, thickness) end
    end
end

local function MakeLabel(parent, colorKey, justify, fontSize)
    local s = parent:CreateFontString(nil, "OVERLAY")
    s:SetFont(NUMBER_FONT, fontSize or NUMBER_FONT_SIZE, "OUTLINE")
    s:SetJustifyH(justify)
    s:SetTextColor(C(colorKey))
    s:SetShadowColor(0, 0, 0, 1)
    s:SetShadowOffset(1, -1)
    s._colorKey = colorKey
    return s
end

local function WireDragHandlers(f, saveFn)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if self:IsMovable() then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        saveFn(self)
    end)
end

local function ApplyFrameLock(f, lockedKey)
    if not f then return end
    local lay = ReapMeterDB and ReapMeterDB.layout
    f:SetMovable(not (lay and lay[lockedKey]))
end
local function ApplyLock()     ApplyFrameLock(frame,     "locked")     end
local function ApplyFuryLock() ApplyFrameLock(furyFrame, "furyLocked") end

local function CreateMeter()
    if frame then return frame end

    frame = CreateFrame("Frame", "ReapMeterFrame", UIParent)
    frame:SetSize(CONTAINER_W, CONTAINER_H)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)

    WireDragHandlers(frame, SaveCurrentPosition)

    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -2)
    bg:SetAllPoints()
    bg:SetColorTexture(C("bg"))

    -- ApplyPhaseMode reconfigures geometry on the first poll.
    local initialGrowthW = VM_THRESHOLD * PX_PER_STACK_BUILD

    local beyondBg = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    beyondBg:SetPoint("TOPLEFT", frame, "TOPLEFT", initialGrowthW, 0)
    beyondBg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    beyondBg:SetColorTexture(C("beyondBuild"))

    local growthBar = CreateFrame("StatusBar", nil, frame)
    growthBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    growthBar:SetSize(initialGrowthW, CONTAINER_H)
    growthBar:SetStatusBarTexture(BAR_TEXTURE)
    growthBar:SetStatusBarColor(C("growthBuild"))
    growthBar:SetMinMaxValues(0, VM_THRESHOLD)
    growthBar:SetValue(0)

    local sfBar = CreateFrame("StatusBar", nil, frame)
    sfBar:SetPoint("LEFT", growthBar:GetStatusBarTexture(), "RIGHT", 0, 0)
    sfBar:SetSize(REAP_CAP_BASE * PX_PER_STACK_BUILD, CONTAINER_H)
    sfBar:SetStatusBarTexture(BAR_TEXTURE)
    sfBar:SetStatusBarColor(C("sfBase"))
    sfBar:SetMinMaxValues(0, REAP_CAP_BASE)
    sfBar:SetValue(0)

    local mocPreview = CreateFrame("StatusBar", nil, frame)
    mocPreview:SetPoint("LEFT", sfBar:GetStatusBarTexture(), "RIGHT", 0, 0)
    mocPreview:SetSize((REAP_CAP_MOC - REAP_CAP_BASE) * PX_PER_STACK_BUILD, CONTAINER_H)
    mocPreview:SetStatusBarTexture(BAR_TEXTURE)
    mocPreview:SetStatusBarColor(C("sfBase"))
    mocPreview:SetMinMaxValues(REAP_CAP_BASE, REAP_CAP_MOC)
    mocPreview:SetValue(REAP_CAP_BASE)
    mocPreview:SetAlpha(MOC_PREVIEW_ALPHA)

    -- MoC duration sub-rail: a thin StatusBar pinned to the bottom edge
    -- of the SF region, inside the bar (1px above the outer bottom
    -- border). Width always matches the full SF capacity so it spans
    -- the visible SF footprint when MoC is up. Frame level forced above
    -- sfBar so it renders on top of the SF gold; a dim warm track shows
    -- where the fill isn't covering as time drains.
    local mocRail = CreateFrame("StatusBar", nil, frame)
    mocRail:SetPoint("BOTTOMLEFT", sfBar, "BOTTOMLEFT", 0, 1)
    mocRail:SetSize(REAP_CAP_MOC * PX_PER_STACK_BUILD, MOC_RAIL_HEIGHT)
    mocRail:SetStatusBarTexture(BAR_TEXTURE)
    mocRail:SetStatusBarColor(C("mocRailFill"))
    mocRail:SetMinMaxValues(0, MOC_DURATION_SEC)
    mocRail:SetValue(0)
    mocRail:SetFrameLevel(sfBar:GetFrameLevel() + 2)
    mocRail:Hide()

    local railTrack = mocRail:CreateTexture(nil, "BACKGROUND")
    railTrack:SetAllPoints()
    railTrack:SetColorTexture(C("mocRailTrack"))

    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(mocRail:GetFrameLevel() + 1)

    local edgeTextures = BuildEdges(overlay, { "top", "bottom", "left", "right" })

    local thresholdLine = overlay:CreateTexture(nil, "OVERLAY", nil, 5)
    thresholdLine:SetPoint("TOP",    frame, "TOPLEFT",    initialGrowthW, 0)
    thresholdLine:SetPoint("BOTTOM", frame, "BOTTOMLEFT", initialGrowthW, 0)
    thresholdLine:SetWidth(2)
    thresholdLine:SetColorTexture(C("thresholdBuild"))

    local growthLabel    = MakeLabel(overlay, "numberLabel", "RIGHT")
    local sfLabel        = MakeLabel(overlay, "sfNumberLabel", "LEFT")
    local csCounterLabel = MakeLabel(overlay, "numberLabel", "LEFT")
    csCounterLabel:SetFormattedText("x%d", csCastCount)
    local showCS = not (ReapMeterDB and ReapMeterDB.layout
                        and ReapMeterDB.layout.showCsCounter == false)
    csCounterLabel:SetShown(showCS)

    frame.bgTexture      = bg
    frame.beyondBg       = beyondBg
    frame.growthBar      = growthBar
    frame.sfBar          = sfBar
    frame.mocPreview     = mocPreview
    frame.mocRail        = mocRail
    frame.mocRailTrack   = railTrack
    frame.edgeTextures   = edgeTextures
    frame.thresholdLine  = thresholdLine
    frame.growthLabel    = growthLabel
    frame.sfLabel        = sfLabel
    frame.csCounterLabel = csCounterLabel
    frame.numberLabels   = { growthLabel, sfLabel, csCounterLabel }

    ApplySoulLabelOffsets()
    ApplySavedPosition()
    return frame
end

-- ============================================================
-- Fury bar. Each segment anchors to the previous segment's fill texture
-- right edge, so the projection chain slides right as fury grows. Values
-- pass straight to StatusBar:SetValue, which accepts secret numbers - we
-- never branch on them in Lua.
-- ============================================================

local function ApplyFuryPosition()
    if not furyFrame then return end
    furyFrame:ClearAllPoints()
    local pos = ReapMeterDB and ReapMeterDB.furyPos
    if type(pos) == "table" and pos.x and pos.y then
        local point    = pos.point or "CENTER"
        local relPoint = pos.relativePoint or "CENTER"
        furyFrame:SetPoint(point, UIParent, relPoint, pos.x, pos.y)
    elseif frame then
        furyFrame:SetPoint("TOP", frame, "BOTTOM", 0, -4)
    else
        furyFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 170)
    end
end

local function SaveFuryPosition()
    if not furyFrame or type(ReapMeterDB) ~= "table" then return end
    local point, _, relPoint, x, y = furyFrame:GetPoint(1)
    ReapMeterDB.furyPos = {
        point         = point,
        relativePoint = relPoint,
        x             = x,
        y             = y,
    }
end

local function CreateFuryBar()
    if furyFrame then return furyFrame end
    local lay = ReapMeterDB and ReapMeterDB.layout or {}
    local W = lay.furyWidth  or FURY_DEFAULT_WIDTH
    local H = lay.furyHeight or FURY_DEFAULT_HEIGHT

    furyFrame = CreateFrame("Frame", "ReapMeterFuryFrame", UIParent)
    furyFrame:SetSize(W, H)
    furyFrame:SetFrameStrata("MEDIUM")
    furyFrame:SetClampedToScreen(true)
    if furyFrame.SetClipsChildren then furyFrame:SetClipsChildren(true) end
    WireDragHandlers(furyFrame, SaveFuryPosition)

    local bg = furyFrame:CreateTexture(nil, "BACKGROUND", nil, -2)
    bg:SetAllPoints()
    bg:SetColorTexture(C("bg"))

    -- Placeholder sizing; ApplyFuryLayout (called from Enable) computes
    -- the real pxPerFury from the player's actual fury max and overwrites.
    local pxPerFury = W / (GetPlayerFuryMax() + REAP_CAST_FURY
                           + REAP_CAP_MOC * REAP_SOUL_FURY)

    local furyFillBar = CreateFrame("StatusBar", nil, furyFrame)
    furyFillBar:SetPoint("TOPLEFT", furyFrame, "TOPLEFT", 0, 0)
    furyFillBar:SetSize(VOID_RAY_COST * pxPerFury, H)
    furyFillBar:SetStatusBarTexture(BAR_TEXTURE)
    furyFillBar:SetStatusBarColor(C("furyFill"))
    furyFillBar:SetMinMaxValues(0, VOID_RAY_COST)
    furyFillBar:SetValue(0)

    -- Sized to the widest possible cast (Devour, 16 fury) so the layout
    -- doesn't have to resize when the player switches in/out of VM.
    local consumePreview = CreateFrame("StatusBar", nil, furyFrame)
    consumePreview:SetPoint("LEFT", furyFillBar:GetStatusBarTexture(), "RIGHT", 0, 0)
    consumePreview:SetSize(CONSUME_PREVIEW_MAX_FURY * pxPerFury, H)
    consumePreview:SetStatusBarTexture(BAR_TEXTURE)
    consumePreview:SetStatusBarColor(C("furyConsume"))
    consumePreview:SetMinMaxValues(0, CONSUME_PREVIEW_MAX_FURY)
    consumePreview:SetValue(0)

    local soulImmolationPreview = CreateFrame("StatusBar", nil, furyFrame)
    soulImmolationPreview:SetPoint("LEFT", consumePreview:GetStatusBarTexture(), "RIGHT", 0, 0)
    soulImmolationPreview:SetSize(SOUL_IMMOLATION.totalFury * pxPerFury, H)
    soulImmolationPreview:SetStatusBarTexture(BAR_TEXTURE)
    soulImmolationPreview:SetStatusBarColor(C("furySoulImmolation"))
    soulImmolationPreview:SetMinMaxValues(0, SOUL_IMMOLATION.totalFury)
    soulImmolationPreview:SetValue(0)

    local flatBar = CreateFrame("StatusBar", nil, furyFrame)
    flatBar:SetPoint("LEFT", soulImmolationPreview:GetStatusBarTexture(), "RIGHT", 0, 0)
    flatBar:SetSize(REAP_CAST_FURY * pxPerFury, H)
    flatBar:SetStatusBarTexture(BAR_TEXTURE)
    flatBar:SetStatusBarColor(C("furyFlat"))
    flatBar:SetMinMaxValues(0, REAP_CAST_FURY)
    flatBar:SetValue(0)

    -- Sized to the active Reap cap (4 base / 10 with MoC) - width resizes
    -- in ApplyFurySoulCap when MoC state changes.
    local soulFuryBar = CreateFrame("StatusBar", nil, furyFrame)
    soulFuryBar:SetPoint("LEFT", flatBar:GetStatusBarTexture(), "RIGHT", 0, 0)
    soulFuryBar:SetSize(REAP_CAP_BASE * REAP_SOUL_FURY * pxPerFury, H)
    soulFuryBar:SetStatusBarTexture(BAR_TEXTURE)
    soulFuryBar:SetStatusBarColor(C("furySoul"))
    soulFuryBar:SetMinMaxValues(0, REAP_CAP_BASE)
    soulFuryBar:SetValue(0)

    -- Anchored to the active soul bar's container RIGHT (not its fill edge)
    -- so the preview's position doesn't slide left when souls are low.
    local soulFuryPreview = CreateFrame("StatusBar", nil, furyFrame)
    soulFuryPreview:SetPoint("LEFT", soulFuryBar, "RIGHT", 0, 0)
    soulFuryPreview:SetSize((REAP_CAP_MOC - REAP_CAP_BASE) * REAP_SOUL_FURY * pxPerFury, H)
    soulFuryPreview:SetStatusBarTexture(BAR_TEXTURE)
    soulFuryPreview:SetStatusBarColor(C("furySoul"))
    soulFuryPreview:SetMinMaxValues(REAP_CAP_BASE, REAP_CAP_MOC)
    soulFuryPreview:SetValue(REAP_CAP_BASE)
    soulFuryPreview:SetAlpha(FURY_PREVIEW_ALPHA)

    local overlay = CreateFrame("Frame", nil, furyFrame)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(soulFuryBar:GetFrameLevel() + 1)

    local edgeTextures = BuildEdges(overlay, { "top", "bottom", "left", "right" })

    local tickX = VOID_RAY_COST * pxPerFury
    local tick = overlay:CreateTexture(nil, "OVERLAY", nil, 5)
    tick:SetPoint("TOP",    furyFrame, "TOPLEFT",    tickX, 0)
    tick:SetPoint("BOTTOM", furyFrame, "BOTTOMLEFT", tickX, 0)
    tick:SetWidth(2)
    tick:SetColorTexture(C("furyTick"))

    -- Label lives on a sibling frame, not on furyFrame's overlay, so the
    -- bar's SetClipsChildren doesn't clip glyphs taller than the bar.
    local labelHost = CreateFrame("Frame", nil, UIParent)
    labelHost:SetFrameStrata(furyFrame:GetFrameStrata())
    labelHost:SetFrameLevel(furyFrame:GetFrameLevel() + 10)
    labelHost:SetAllPoints(furyFrame)

    local furyLabel = MakeLabel(labelHost, "furyLabel", "CENTER",
                                lay.furyFont or DEFAULT_FONT)
    furyLabel:SetPoint("CENTER", labelHost, "CENTER", 0, 0)

    furyFrame.bgTexture       = bg
    furyFrame.furyFillBar     = furyFillBar
    furyFrame.consumePreview  = consumePreview
    furyFrame.soulImmolationPreview = soulImmolationPreview
    furyFrame.flatBar         = flatBar
    furyFrame.soulFuryBar     = soulFuryBar
    furyFrame.soulFuryPreview = soulFuryPreview
    furyFrame.edgeTextures    = edgeTextures
    furyFrame.tick            = tick
    furyFrame.furyLabel       = furyLabel

    ApplyFuryPosition()
    ApplyFuryLayout()
    return furyFrame
end

-- Runs when anything that affects pxPerFury changes (container size,
-- fury max, font). Sizes every segment and repositions the tick.
-- Bar axis is 0..furyMax; past-max projection is clipped by
-- SetClipsChildren on the container.
function ApplyFuryLayout()
    if not furyFrame then return end
    local lay = ReapMeterDB and ReapMeterDB.layout or {}
    local W    = lay.furyWidth  or FURY_DEFAULT_WIDTH
    local H    = lay.furyHeight or FURY_DEFAULT_HEIGHT
    local font = lay.furyFont   or DEFAULT_FONT

    furyFrame:SetSize(W, H)

    local furyMax = GetPlayerFuryMax()
    local pxPerFury = W / furyMax
    furyFrame._pxPerFury = pxPerFury
    furyFrame._height    = H

    local fillBar = furyFrame.furyFillBar
    fillBar:SetSize(W, H)
    fillBar:SetMinMaxValues(0, furyMax)

    furyFrame.consumePreview:SetSize(CONSUME_PREVIEW_MAX_FURY * pxPerFury, H)
    furyFrame.soulImmolationPreview:SetSize(SOUL_IMMOLATION.totalFury * pxPerFury, H)
    furyFrame.flatBar:SetSize(REAP_CAST_FURY * pxPerFury, H)
    furyFrame.soulFuryPreview:SetSize((REAP_CAP_MOC - REAP_CAP_BASE) * REAP_SOUL_FURY * pxPerFury, H)
    furyFrame.soulFuryPreview:SetMinMaxValues(REAP_CAP_BASE, REAP_CAP_MOC)

    local tickX = VOID_RAY_COST * pxPerFury
    furyFrame.tick:ClearAllPoints()
    furyFrame.tick:SetPoint("TOP",    furyFrame, "TOPLEFT",    tickX, 0)
    furyFrame.tick:SetPoint("BOTTOM", furyFrame, "BOTTOMLEFT", tickX, 0)

    furyFrame.furyLabel:SetFont(NUMBER_FONT, font, "OUTLINE")

    ApplyBorderThickness()
    ApplyFuryLabelOffset()
    ApplyFurySoulCap(lastMoCActive == true)
end

-- Minimal MoC-dependent work: active soul bar cap + preview visibility.
-- Called on every MoC flip; everything size-invariant lives in ApplyFuryLayout.
function ApplyFurySoulCap(mocActive)
    if not furyFrame or not furyFrame._pxPerFury then return end
    local cap = mocActive and REAP_CAP_MOC or REAP_CAP_BASE
    local active = furyFrame.soulFuryBar
    active:SetSize(cap * REAP_SOUL_FURY * furyFrame._pxPerFury, furyFrame._height)
    active:SetMinMaxValues(0, cap)

    furyFrame.soulFuryPreview:SetShown(
        not mocActive and ShowFuryMocPreviewPref() and lastVMPhase ~= true
    )
end

local function ApplyFurySize()
    ApplyFuryLayout()
    ApplyFuryLock()
end

function ApplyFuryColors()
    if not furyFrame then return end
    furyFrame.bgTexture:SetColorTexture(C("bg"))
    for _, t in ipairs(furyFrame.edgeTextures) do
        t:SetColorTexture(C("edge"))
    end
    furyFrame.furyFillBar:SetStatusBarColor(C("furyFill"))
    furyFrame.consumePreview:SetStatusBarColor(C("furyConsume"))
    furyFrame.soulImmolationPreview:SetStatusBarColor(C("furySoulImmolation"))
    furyFrame.flatBar:SetStatusBarColor(C("furyFlat"))
    furyFrame.soulFuryBar:SetStatusBarColor(C("furySoul"))
    furyFrame.soulFuryPreview:SetStatusBarColor(C("furySoul"))
    furyFrame.tick:SetColorTexture(C("furyTick"))
    furyFrame.furyLabel:SetTextColor(C("furyLabel"))
end

-- ============================================================
-- Live sizing: width / height / font are user-settable via the Settings
-- panel and persist in ReapMeterDB.layout. Changes propagate to the live
-- frame without a /reload.
-- ============================================================

function RecomputeDerived()
    PX_PER_STACK_VM     = CONTAINER_W / (CS_AURA_MAX + REAP_CAP_MOC)
    PX_PER_STACK_BUILD  = CONTAINER_W / (VM_THRESHOLD + REAP_CAP_MOC)
    MOC_RAIL_HEIGHT     = math.max(2, math.floor(CONTAINER_H / 6))
    if currentPxPerStack == nil then currentPxPerStack = PX_PER_STACK_BUILD end
end

local function LoadSizesFromDB()
    if type(ReapMeterDB) ~= "table" then return end
    ReapMeterDB.layout = ReapMeterDB.layout or {}
    local lay = ReapMeterDB.layout
    if type(lay.width)          ~= "number"  then lay.width          = DEFAULT_WIDTH    end
    if type(lay.height)         ~= "number"  then lay.height         = DEFAULT_HEIGHT   end
    if type(lay.font)           ~= "number"  then lay.font           = DEFAULT_FONT     end
    if type(lay.locked)         ~= "boolean" then lay.locked         = DEFAULT_LOCKED   end
    if type(lay.fontKey)        ~= "string"  then lay.fontKey        = DEFAULT_FONT_KEY end
    if LEGACY_FONT_KEYS[lay.fontKey] then lay.fontKey = LEGACY_FONT_KEYS[lay.fontKey] end
    if LSM and not LSM:Fetch("font", lay.fontKey) then
        warn(L["msg_font_fallback"], tostring(lay.fontKey), DEFAULT_FONT_KEY)
    end
    if type(lay.showSoulBar)    ~= "boolean" then lay.showSoulBar    = true            end
    if type(lay.showMocPreview) ~= "boolean" then lay.showMocPreview = true            end
    if type(lay.showCsCounter)  ~= "boolean" then lay.showCsCounter  = true            end
    if type(lay.showFuryBar)    ~= "boolean" then lay.showFuryBar    = true            end
    if type(lay.showFuryMocPreview) ~= "boolean" then lay.showFuryMocPreview = false   end
    if type(lay.showConsumePreview) ~= "boolean" then lay.showConsumePreview = true    end
    if type(lay.showSoulImmolationPreview) ~= "boolean" then lay.showSoulImmolationPreview = true end
    if type(lay.furyWidth)      ~= "number"  then lay.furyWidth      = FURY_DEFAULT_WIDTH  end
    if type(lay.furyHeight)     ~= "number"  then lay.furyHeight     = FURY_DEFAULT_HEIGHT end
    if type(lay.furyFont)       ~= "number"  then lay.furyFont       = DEFAULT_FONT    end
    if type(lay.furyLocked)     ~= "boolean" then lay.furyLocked     = false           end
    if type(lay.borderThickness)   ~= "number" then lay.borderThickness   = 1 end
    if type(lay.soulLabelGap)      ~= "number" then lay.soulLabelGap      = 4 end
    if type(lay.soulLabelYOffset)  ~= "number" then lay.soulLabelYOffset  = 0 end
    if type(lay.furyLabelXOffset)  ~= "number" then lay.furyLabelXOffset  = 0 end
    if type(lay.furyLabelYOffset)  ~= "number" then lay.furyLabelYOffset  = 0 end
    lay.showVoidRayTick = nil
    if type(ReapMeterDB.debug) ~= "boolean" then ReapMeterDB.debug = false end

    if (ReapMeterDB.colorVersion or 0) < COLOR_VERSION then
        ReapMeterDB.colors = {}
        ReapMeterDB.colorVersion = COLOR_VERSION
    end
    ReapMeterDB.colors = ReapMeterDB.colors or {}
    for key, def in pairs(DEFAULT_COLORS) do
        if type(ReapMeterDB.colors[key]) ~= "table" then
            ReapMeterDB.colors[key] = CopyColor(def)
        end
    end

    CONTAINER_W      = lay.width
    CONTAINER_H      = lay.height
    NUMBER_FONT_SIZE = lay.font
    NUMBER_FONT      = FontPath(lay.fontKey)
    debugOn          = ReapMeterDB.debug
    RecomputeDerived()
end

function ApplySoulLabelOffsets()
    if not frame then return end
    local lay = ReapMeterDB.layout
    local gap, yOff = lay.soulLabelGap, lay.soulLabelYOffset

    frame.growthLabel:ClearAllPoints()
    frame.growthLabel:SetPoint("RIGHT", frame.thresholdLine, "LEFT", -gap, yOff)

    frame.sfLabel:ClearAllPoints()
    frame.sfLabel:SetPoint("LEFT", frame.thresholdLine, "RIGHT", gap, yOff)

    frame.csCounterLabel:ClearAllPoints()
    frame.csCounterLabel:SetPoint("LEFT", frame, "RIGHT", gap, yOff)
end

function ApplyFuryLabelOffset()
    if not furyFrame or not furyFrame.furyLabel then return end
    local lay = ReapMeterDB.layout
    local host = furyFrame.furyLabel:GetParent()
    furyFrame.furyLabel:ClearAllPoints()
    furyFrame.furyLabel:SetPoint("CENTER", host, "CENTER", lay.furyLabelXOffset, lay.furyLabelYOffset)
end

local function ApplySize()
    RecomputeDerived()
    if not frame then return end
    frame:SetSize(CONTAINER_W, CONTAINER_H)
    for _, label in ipairs(frame.numberLabels) do
        label:SetFont(NUMBER_FONT, NUMBER_FONT_SIZE, "OUTLINE")
    end
    if lastVMPhase   ~= nil then ApplyPhaseMode(lastVMPhase == true) end
    if lastMoCActive ~= nil then ApplySFCap(lastMoCActive == true) end
    ApplyLock()
end

-- File-scope: open color-picker rows register their swatch frame here so
-- ApplyColors can repaint them live while the Settings panel is visible.
local activeColorSwatches = {}

local function ApplyColors()
    if not frame then return end
    frame.bgTexture:SetColorTexture(C("bg"))
    for _, t in ipairs(frame.edgeTextures) do
        t:SetColorTexture(C("edge"))
    end
    frame.mocRail:SetStatusBarColor(C("mocRailFill"))
    frame.mocRailTrack:SetColorTexture(C("mocRailTrack"))
    frame.mocPreview:SetStatusBarColor(C("sfBase"))
    for _, lbl in ipairs(frame.numberLabels) do
        lbl:SetTextColor(C(lbl._colorKey))
    end

    local inVM = lastVMPhase == true
    frame.growthBar:SetStatusBarColor(C(inVM and "growthVM" or "growthBuild"))
    frame.beyondBg:SetColorTexture(C(inVM and "beyondVM" or "beyondBuild"))
    frame.thresholdLine:SetColorTexture(C(inVM and "thresholdVM" or "thresholdBuild"))

    local moc = lastMoCActive == true
    frame.sfBar:SetStatusBarColor(C(moc and "sfMoc" or "sfBase"))

    ApplyFuryColors()

    for sw, key in pairs(activeColorSwatches) do
        sw:SetColorTexture(C(key))
    end
end

function UpdateFuryVisibility()
    if not furyFrame then return end
    furyFrame:SetShown(ShowFuryBarPref())
    local hideProjection = lastVMPhase == true
    furyFrame.flatBar:SetShown(not hideProjection)
    furyFrame.soulFuryBar:SetShown(not hideProjection)
    ApplyFurySoulCap(lastMoCActive == true)
end

local function UpdateSoulBarVisibility()
    if not frame then return end
    frame:SetShown(ShowSoulBarPref())
    if biteFrame then biteFrame:SetShown(ShowSoulBarPref() and devourersBiteKnown) end
end

-- Standalone polling frame so UpdateMeter keeps firing even when the user
-- hides one or both display frames (OnUpdate only fires while shown).
local pollFrame
local function EnsurePollFrame()
    if pollFrame then return end
    pollFrame = CreateFrame("Frame")
    local accum = 0
    pollFrame:SetScript("OnUpdate", function(_, elapsed)
        accum = accum + elapsed
        if accum < 0.1 then return end
        accum = 0
        UpdateMeter()
    end)
end

local function Enable()
    if not frame then CreateMeter() end
    frame:SetShown(ShowSoulBarPref())
    ApplyLock()

    if not furyFrame then CreateFuryBar() end
    UpdateFuryVisibility()
    ApplyFuryLock()
    if not biteFrame then CreateBiteTracker() end
    biteFrame:SetShown(ShowSoulBarPref() and devourersBiteKnown)

    EnsurePollFrame()
    pollFrame:Show()
    UpdateMeter()
end

local function Disable()
    if pollFrame then pollFrame:Hide() end
    if frame    then frame:Hide()    end
    if furyFrame then furyFrame:Hide() end
    if biteFrame then biteFrame:Hide() end
end

local function Refresh()
    RefreshSpecCache()
    RefreshScythesEmbrace()
    RefreshDevourersBiteKnown()
    RefreshSoulGlutton()
    if IsDDH() then Enable() else Disable() end
end

-- ============================================================
-- CDM auto-setup: ensure tracked spells live in CDM's tracked-buffs
-- category. Required for MoC; CS and VM are NeverSecret but tracking
-- gives the user CDM icons alongside our meter.
-- ============================================================

-- "Not now" suppresses re-prompts until /reload. SetupAll clears it.
local cdmPromptDismissed = false
local cdmCheckPending = false

-- Read the current category from CooldownViewerSettings:GetDataProvider();
-- the global CooldownViewerDataProvider is a separate uninitialized instance
-- and returns DEFAULT categories only.
local function FindCDMCooldownIDForSpells(targetSpellIds)
    if not C_CooldownViewer or not C_CooldownViewer.GetCooldownViewerCategorySet then
        return nil
    end
    local targetSet = {}
    for _, sid in ipairs(targetSpellIds) do targetSet[sid] = true end

    -- Walk every category, not just the visible four: GetCooldownViewerCategorySet
    -- reflects the spell's *current* category, so a cooldown the user moved to
    -- HiddenAura/HiddenSpell is invisible to a visible-only walk and we'd
    -- silently fail to find it.
    local foundID
    for _, cat in pairs(Enum.CooldownViewerCategory) do
        local ok, ids = pcall(C_CooldownViewer.GetCooldownViewerCategorySet, cat, true)
        if ok and ids then
            for _, id in ipairs(ids) do
                local ok2, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, id)
                if ok2 and CDMInfoMatchesSet(info, targetSet) then
                    foundID = id
                    break
                end
            end
        end
        if foundID then break end
    end
    if not foundID then return nil end

    local currentCat
    if CooldownViewerSettings and CooldownViewerSettings.GetDataProvider then
        local okp, provider = pcall(CooldownViewerSettings.GetDataProvider,
                                    CooldownViewerSettings)
        if okp and provider and provider.GetCooldownInfoForID then
            local oki, info = pcall(provider.GetCooldownInfoForID, provider, foundID)
            if oki and info then currentCat = info.category end
        end
    end
    return foundID, currentCat
end

local CATEGORY_NAMES = {}
local function CategoryName(cat)
    if not next(CATEGORY_NAMES) and Enum and Enum.CooldownViewerCategory then
        for k, v in pairs(Enum.CooldownViewerCategory) do
            CATEGORY_NAMES[v] = k
        end
    end
    return CATEGORY_NAMES[cat] or tostring(cat)
end

-- Snapshot once per saved-vars lifetime so the restore path always reverts
-- to the user's pre-ReapMeter state.
local function CaptureCDMSnapshot()
    if not C_CooldownViewer or not C_CooldownViewer.GetLayoutData then return end
    if type(ReapMeterDB) ~= "table" then return end
    if type(ReapMeterDB.cdmBackup) == "string" and ReapMeterDB.cdmBackup ~= "" then
        return
    end
    local ok, data = pcall(C_CooldownViewer.GetLayoutData)
    if ok and type(data) == "string" and data ~= "" then
        ReapMeterDB.cdmBackup = data
    end
end

local function HasCDMSnapshot()
    return type(ReapMeterDB) == "table"
        and type(ReapMeterDB.cdmBackup) == "string"
        and ReapMeterDB.cdmBackup ~= ""
end

local TRACKED_SPELLS = {
    { label = L["ability_cs"],  spellIDs = { CS_SPELLID } },
    { label = L["ability_vm"],  spellIDs = { VM_STACK_SPELLID } },
    { label = L["ability_moc"], spellIDs = MOC_SPELLIDS },
    { label = L["ability_sf"],  spellIDs = SF_SPELLIDS },
}

local function IsVisibleCategory(cat)
    return cat == Enum.CooldownViewerCategory.TrackedBuff
        or cat == Enum.CooldownViewerCategory.TrackedBar
        or cat == Enum.CooldownViewerCategory.Essential
        or cat == Enum.CooldownViewerCategory.Utility
end

local function IsHiddenCategory(cat)
    return cat == Enum.CooldownViewerCategory.HiddenSpell
        or cat == Enum.CooldownViewerCategory.HiddenAura
end

-- SetCooldownToCategory taints CDM's data provider for the rest of the
-- session; securecall scrubs taint so it doesn't cascade into other
-- Blizzard frames, and ReloadUI clears residual session state. Skip
-- NotifyListeners: its refresh cascade also propagates taint to viewers.
local function ApplyBatchAndReload(moves, summary)
    if InCombatLockdown and InCombatLockdown() then
        warn(L["msg_cdm_combat"])
        return false
    end
    if #moves == 0 then
        info(L["msg_cdm_nothing"])
        return true
    end
    if not (CooldownViewerSettings and CooldownViewerSettings.GetDataProvider) then
        warn(L["msg_cdm_missing"])
        return false
    end
    CaptureCDMSnapshot()
    local provider = CooldownViewerSettings:GetDataProvider()
    if not provider or not provider.SetCooldownToCategory then
        warn(L["msg_cdm_no_provider"])
        return false
    end
    for _, m in ipairs(moves) do
        pcall(securecall, provider.SetCooldownToCategory, provider, m.cdID, m.targetCat)
    end
    if provider.MarkDirty then
        pcall(securecall, provider.MarkDirty, provider)
    end
    local lm = provider.GetLayoutManager and provider:GetLayoutManager()
    if lm and lm.SaveLayouts then
        pcall(securecall, lm.SaveLayouts, lm)
    end
    info(L["msg_cdm_reload"], summary)
    ReloadUI()
    return true
end

local function CollectMoves(targetCat, alreadyOK)
    local moves = {}
    for _, entry in ipairs(TRACKED_SPELLS) do
        local cdID, currentCat = FindCDMCooldownIDForSpells(entry.spellIDs)
        if not cdID then
            warn(L["msg_cdm_not_found"], entry.label)
        elseif alreadyOK(currentCat) then
            info(L["msg_cdm_already"], entry.label, cdID, CategoryName(currentCat))
        else
            table.insert(moves, { cdID = cdID, targetCat = targetCat, label = entry.label })
            info(L["msg_cdm_queued"], entry.label, cdID, CategoryName(currentCat), CategoryName(targetCat))
        end
    end
    return moves
end

local function SetupAll()
    cdmPromptDismissed = false
    local moves = CollectMoves(Enum.CooldownViewerCategory.TrackedBuff, IsVisibleCategory)
    return ApplyBatchAndReload(moves, L["msg_cdm_setup"]:format(#moves))
end

local function UnsetupAll()
    local moves = CollectMoves(Enum.CooldownViewerCategory.HiddenAura, IsHiddenCategory)
    return ApplyBatchAndReload(moves, L["msg_cdm_unsetup"]:format(#moves))
end

local function RestoreCDMLayout()
    if not HasCDMSnapshot() then
        warn(L["msg_cdm_no_snapshot"])
        return false
    end
    if not (C_CooldownViewer and C_CooldownViewer.SetLayoutData) then
        warn(L["msg_cdm_setlayout_missing"])
        return false
    end
    info(L["msg_cdm_restoring"])
    pcall(C_CooldownViewer.SetLayoutData, ReapMeterDB.cdmBackup)
    ReloadUI()
    return true
end

-- Custom popup (avoiding StaticPopupDialogs - that global table taints
-- in 12.0.x and the taint cascades into every other StaticPopup_Show call
-- this session, blocking secure actions in unrelated frames).
local setupDialog
local function ShowSetupDialog(missing)
    if not setupDialog then
        local d = CreateFrame("Frame", "ReaperSetupDialog", UIParent, "BackdropTemplate")
        d:SetSize(420, 180)
        d:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
        d:SetFrameStrata("DIALOG")
        d:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 },
        })
        d:SetMovable(true)
        d:EnableMouse(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", d.StartMoving)
        d:SetScript("OnDragStop",  d.StopMovingOrSizing)
        d:SetScript("OnKeyDown", function(self, key)
            if key == "ESCAPE" then self:Hide() end
        end)
        d:SetPropagateKeyboardInput(true)

        local title = d:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", d, "TOP", 0, -16)
        title:SetText(L["cdm_dialog_title"])

        local body = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        body:SetPoint("TOPLEFT",  d, "TOPLEFT",  20,  -42)
        body:SetPoint("TOPRIGHT", d, "TOPRIGHT", -20, -42)
        body:SetJustifyH("LEFT")
        body:SetJustifyV("TOP")
        d.bodyText = body

        local accept = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
        accept:SetSize(140, 24)
        accept:SetPoint("BOTTOMRIGHT", d, "BOTTOM", -6, 14)
        accept:SetText(L["cdm_dialog_accept"])
        accept:SetScript("OnClick", function()
            d:Hide()
            SetupAll()  -- triggers reload
        end)

        local cancel = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
        cancel:SetSize(140, 24)
        cancel:SetPoint("BOTTOMLEFT", d, "BOTTOM", 6, 14)
        cancel:SetText(L["cdm_dialog_cancel"])
        cancel:SetScript("OnClick", function()
            d:Hide()
            cdmPromptDismissed = true
        end)

        setupDialog = d
    end
    local lines = {}
    for _, label in ipairs(missing) do
        table.insert(lines, "  - " .. label)
    end
    setupDialog.bodyText:SetText(L["cdm_dialog_text"]:format(table.concat(lines, "\n")))
    setupDialog:Show()
end

-- Re-runs on zone, spec change, and combat end so mid-session CDM drift
-- (manual edits, profile imports, other addons) is caught.
local function CheckCDMSetup()
    if cdmPromptDismissed then return end
    if not IsDDH() then return end
    if setupDialog and setupDialog:IsShown() then return end
    if InCombatLockdown and InCombatLockdown() then return end

    local missing = {}
    for _, entry in ipairs(TRACKED_SPELLS) do
        local cdID, currentCat = FindCDMCooldownIDForSpells(entry.spellIDs)
        if cdID and not IsVisibleCategory(currentCat) then
            table.insert(missing, entry.label)
        end
    end
    if #missing == 0 then return end
    ShowSetupDialog(missing)
end

-- Coalesces overlapping triggers (e.g. login fires PLAYER_LOGIN +
-- PLAYER_ENTERING_WORLD + PLAYER_SPECIALIZATION_CHANGED in quick succession)
-- so the scan runs once. Delay covers CDM's async populate after ADDON_LOADED.
local function ScheduleCDMCheck(delay)
    if cdmCheckPending or cdmPromptDismissed then return end
    if not (C_Timer and C_Timer.After) then return end
    cdmCheckPending = true
    C_Timer.After(delay, function()
        cdmCheckPending = false
        CheckCDMSetup()
    end)
end

-- hooksecurefunc keeps our callback off CDM's secure path. SetLayoutData
-- imports skip SetCooldownToCategory but typically trigger a reload, which
-- PLAYER_ENTERING_WORLD catches.
local function InstallCDMHook()
    if not hooksecurefunc then return end
    if not (CooldownViewerSettings and CooldownViewerSettings.GetDataProvider) then return end
    local okp, provider = pcall(CooldownViewerSettings.GetDataProvider, CooldownViewerSettings)
    if not okp or type(provider) ~= "table" then return end
    if type(provider.SetCooldownToCategory) ~= "function" then return end
    pcall(hooksecurefunc, provider, "SetCooldownToCategory", function()
        ScheduleCDMCheck(0.5)
    end)
end

-- Forward-declared so RegisterSettings's button callbacks can reach them
-- (definitions live in the Diagnostics section below).
local DumpState
local DumpCDMViewer

local settingsCategory
local function RegisterSettings()
    if settingsCategory or not Settings or not Settings.RegisterAddOnCategory then
        return
    end
    if type(ReapMeterDB) ~= "table" or type(ReapMeterDB.layout) ~= "table" then
        return
    end

    local category, layout = Settings.RegisterVerticalLayoutCategory("Reaper")

    local function registerSetting(key, varType, db, label)
        return Settings.RegisterAddOnSetting(
            category, "RM_" .. key, key, db, varType, label, db[key])
    end
    local function addSlider(label, key, minVal, maxVal, step, onChange, tooltip)
        local setting = registerSetting(key, Settings.VarType.Number, ReapMeterDB.layout, label)
        setting:SetValueChangedCallback(function(_, value) onChange(value); ApplySize() end)
        local options = Settings.CreateSliderOptions(minVal, maxVal, step)
        if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
            options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        end
        Settings.CreateSlider(category, setting, options, tooltip)
    end
    local function addCheckbox(label, key, db, tooltip, onChange)
        local setting = registerSetting(key, Settings.VarType.Boolean, db, label)
        setting:SetValueChangedCallback(function(_, value) onChange(value) end)
        Settings.CreateCheckbox(category, setting, tooltip)
    end
    local function addButton(left, right, fn, tooltip)
        layout:AddInitializer(CreateSettingsButtonInitializer(left, right, fn, tooltip, true))
    end
    local function addSection(name)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(name))
    end

    addSection(L["soul_bar_section"])
    addCheckbox(L["show_soul_bar"], "showSoulBar", ReapMeterDB.layout,
        L["show_soul_bar_desc"],
        UpdateSoulBarVisibility)
    addSlider(L["bar_width"],  "width",  100, 1200, 1, function(v) CONTAINER_W      = v end, L["bar_width_desc"])
    addSlider(L["bar_height"], "height",  10,  100, 1, function(v) CONTAINER_H      = v end, L["bar_height_desc"])
    addSlider(L["font_size"],  "font",     6,   32, 1, function(v) NUMBER_FONT_SIZE = v end, L["font_size_desc"])

    local fontSetting = registerSetting("fontKey", Settings.VarType.String, ReapMeterDB.layout, L["font"])
    fontSetting:SetValueChangedCallback(function(_, value)
        NUMBER_FONT = FontPath(value)
        ApplySize()
        ApplyFurySize()
    end)
    Settings.CreateDropdown(category, fontSetting, function()
        local container = Settings.CreateControlTextContainer()
        for _, name in ipairs(FontList()) do container:Add(name, name) end
        return container:GetData()
    end, L["font_desc"])

    addCheckbox(L["lock_soul_bar"], "locked", ReapMeterDB.layout,
        L["lock_soul_bar_desc"], ApplyLock)

    addCheckbox(L["show_moc_preview"], "showMocPreview", ReapMeterDB.layout,
        L["show_moc_preview_desc"],
        function()
            if frame then ApplySFCap(lastMoCActive == true) end
        end)

    addCheckbox(L["show_cs_counter"], "showCsCounter", ReapMeterDB.layout,
        L["show_cs_counter_desc"],
        function()
            if frame and frame.csCounterLabel then
                frame.csCounterLabel:SetShown(ReapMeterDB.layout.showCsCounter ~= false)
            end
        end)

    addButton(L["row_soul_bar_position"], L["reset_soul_pos"], function()
        if type(ReapMeterDB) == "table" then ReapMeterDB.framePos = nil end
        ApplySavedPosition()
    end, L["reset_soul_pos_desc"])

    addSection(L["fury_bar_section"])
    addCheckbox(L["show_fury_bar"], "showFuryBar", ReapMeterDB.layout,
        L["show_fury_bar_desc"],
        UpdateFuryVisibility)

    local function addFurySlider(label, key, minVal, maxVal, step, tooltip)
        local setting = registerSetting(key, Settings.VarType.Number, ReapMeterDB.layout, label)
        setting:SetValueChangedCallback(function(_, value)
            ReapMeterDB.layout[key] = value
            ApplyFurySize()
        end)
        local options = Settings.CreateSliderOptions(minVal, maxVal, step)
        if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
            options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        end
        Settings.CreateSlider(category, setting, options, tooltip)
    end

    addFurySlider(L["bar_width"],      "furyWidth",  100, 1200, 1, L["fury_width_desc"])
    addFurySlider(L["bar_height"],     "furyHeight",   8,   60, 1, L["fury_height_desc"])
    addFurySlider(L["fury_font_size"], "furyFont",     6,   32, 1, L["fury_font_size_desc"])

    addCheckbox(L["show_fury_moc_preview"], "showFuryMocPreview", ReapMeterDB.layout,
        L["show_fury_moc_preview_desc"],
        function()
            if furyFrame then ApplyFurySoulCap(lastMoCActive == true) end
        end)

    addCheckbox(L["show_consume_preview"], "showConsumePreview", ReapMeterDB.layout,
        L["show_consume_preview_desc"], UpdateMeter)

    addCheckbox(L["show_soul_immolation_preview"], "showSoulImmolationPreview", ReapMeterDB.layout,
        L["show_soul_immolation_preview_desc"], UpdateMeter)

    addCheckbox(L["lock_fury_bar"], "furyLocked", ReapMeterDB.layout,
        L["lock_fury_bar_desc"], ApplyFuryLock)
    addButton(L["row_fury_bar_position"], L["reset_fury_pos"], function()
        if type(ReapMeterDB) == "table" then ReapMeterDB.furyPos = nil end
        ApplyFuryPosition()
    end, L["reset_fury_pos_desc"])

    addSection(L["borders_labels_section"])

    local function addLayoutSlider(label, key, minVal, maxVal, step, onApply, tooltip)
        local setting = registerSetting(key, Settings.VarType.Number, ReapMeterDB.layout, label)
        setting:SetValueChangedCallback(function(_, value)
            ReapMeterDB.layout[key] = value
            if onApply then onApply() end
        end)
        local options = Settings.CreateSliderOptions(minVal, maxVal, step)
        if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
            options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        end
        Settings.CreateSlider(category, setting, options, tooltip)
    end

    addLayoutSlider(L["border_thickness"], "borderThickness", 1, 5, 1,
        ApplyBorderThickness, L["border_thickness_desc"])
    addLayoutSlider(L["soul_label_gap"], "soulLabelGap", 0, 30, 1,
        ApplySoulLabelOffsets, L["soul_label_gap_desc"])
    addLayoutSlider(L["soul_label_y_offset"], "soulLabelYOffset", -30, 30, 1,
        ApplySoulLabelOffsets, L["soul_label_y_offset_desc"])
    addLayoutSlider(L["fury_label_x_offset"], "furyLabelXOffset", -300, 300, 1,
        ApplyFuryLabelOffset, L["fury_label_x_offset_desc"])
    addLayoutSlider(L["fury_label_y_offset"], "furyLabelYOffset", -30, 30, 1,
        ApplyFuryLabelOffset, L["fury_label_y_offset_desc"])

    addSection(L["colors_section"])

    local function attachSwatch(row, key)
        local sw = row._rmColorSwatch
        if not sw then
            local border = row:CreateTexture(nil, "OVERLAY", nil, 5)
            border:SetColorTexture(0, 0, 0, 1)
            local inner = row:CreateTexture(nil, "OVERLAY", nil, 6)
            inner:SetPoint("TOPLEFT",     border, "TOPLEFT",     1, -1)
            inner:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -1, 1)
            row._rmColorSwatch = inner
            row._rmColorBorder = border
            sw = inner
        end
        local anchor = row.Button or row.Control or row
        local relPoint = (anchor == row) and "RIGHT" or "LEFT"
        local xOff = (anchor == row) and -160 or -8
        row._rmColorBorder:ClearAllPoints()
        row._rmColorBorder:SetPoint("RIGHT", anchor, relPoint, xOff, 0)
        row._rmColorBorder:SetSize(22, 16)
        row._rmColorBorder:Show()
        sw:SetColorTexture(C(key))
        sw:Show()
        activeColorSwatches[sw] = key
    end

    local function detachSwatch(row)
        local sw = row._rmColorSwatch
        if not sw then return end
        activeColorSwatches[sw] = nil
        sw:Hide()
        if row._rmColorBorder then row._rmColorBorder:Hide() end
    end

    local function addColorPicker(label, key, tooltip)
        local function openPicker()
            local snapshot = CopyColor(ReapMeterDB.colors[key] or DEFAULT_COLORS[key])
            local function onChange()
                local nr, ng, nb = ColorPickerFrame:GetColorRGB()
                local na = ColorPickerFrame.GetColorAlpha
                    and ColorPickerFrame:GetColorAlpha()
                    or snapshot[4]
                ReapMeterDB.colors[key] = { nr, ng, nb, na }
                ApplyColors()
            end
            local function onCancel()
                ReapMeterDB.colors[key] = snapshot
                ApplyColors()
            end
            if ColorPickerFrame.SetupColorPickerAndShow then
                ColorPickerFrame:SetupColorPickerAndShow({
                    r = snapshot[1], g = snapshot[2], b = snapshot[3],
                    opacity = snapshot[4], hasOpacity = true,
                    swatchFunc  = onChange,
                    opacityFunc = onChange,
                    cancelFunc  = onCancel,
                })
            end
        end

        local init = CreateSettingsButtonInitializer(label, L["choose"], openPicker, tooltip, true)
        local origInit, origReset = init.InitFrame, init.Resetter
        init.InitFrame = function(self, row)
            if origInit then origInit(self, row) end
            attachSwatch(row, key)
        end
        init.Resetter = function(self, row)
            if origReset then origReset(self, row) end
            detachSwatch(row)
        end
        layout:AddInitializer(init)
    end

    addSection(L["colors_shared_section"])
    addColorPicker(L["color_bg"],              "bg",             L["color_bg_desc"])
    addColorPicker(L["color_edge"],            "edge",           L["color_edge_desc"])

    addSection(L["colors_soul_section"])
    addColorPicker(L["color_growth_build"],    "growthBuild",    L["color_growth_build_desc"])
    addColorPicker(L["color_threshold_build"], "thresholdBuild", L["color_threshold_build_desc"])
    addColorPicker(L["color_beyond_build"],    "beyondBuild",    L["color_beyond_build_desc"])
    addColorPicker(L["color_growth_vm"],       "growthVM",       L["color_growth_vm_desc"])
    addColorPicker(L["color_threshold_vm"],    "thresholdVM",    L["color_threshold_vm_desc"])
    addColorPicker(L["color_beyond_vm"],       "beyondVM",       L["color_beyond_vm_desc"])
    addColorPicker(L["color_sf_base"],         "sfBase",         L["color_sf_base_desc"])
    addColorPicker(L["color_sf_moc"],          "sfMoc",          L["color_sf_moc_desc"])
    addColorPicker(L["color_moc_rail_fill"],   "mocRailFill",    L["color_moc_rail_fill_desc"])
    addColorPicker(L["color_moc_rail_track"],  "mocRailTrack",   L["color_moc_rail_track_desc"])
    addColorPicker(L["color_number_label"],    "numberLabel",    L["color_number_label_desc"])
    addColorPicker(L["color_sf_number_label"], "sfNumberLabel",  L["color_sf_number_label_desc"])

    addSection(L["colors_fury_section"])
    addColorPicker(L["color_fury_fill"],       "furyFill",       L["color_fury_fill_desc"])
    addColorPicker(L["color_fury_consume"],    "furyConsume",    L["color_fury_consume_desc"])
    addColorPicker(L["color_fury_soul_immolation"], "furySoulImmolation", L["color_fury_soul_immolation_desc"])
    addColorPicker(L["color_fury_flat"],       "furyFlat",       L["color_fury_flat_desc"])
    addColorPicker(L["color_fury_soul"],       "furySoul",       L["color_fury_soul_desc"])
    addColorPicker(L["color_fury_tick"],       "furyTick",       L["color_fury_tick_desc"])
    addColorPicker(L["color_fury_label"],      "furyLabel",      L["color_fury_label_desc"])

    addButton(L["row_all_colors"], L["reset_colors"], function()
        ReapMeterDB.colors = {}
        for k, v in pairs(DEFAULT_COLORS) do
            ReapMeterDB.colors[k] = CopyColor(v)
        end
        ApplyColors()
    end, L["reset_colors_desc"])

    addSection(L["cdm_section"])
    addButton(L["row_tracked_spells"], L["cdm_add"], SetupAll, L["cdm_add_desc"])
    addButton("", L["cdm_remove"],  UnsetupAll,       L["cdm_remove_desc"])
    addButton("", L["cdm_restore"], RestoreCDMLayout, L["cdm_restore_desc"])

    addSection(L["diagnostics_section"])
    addCheckbox(L["debug_logging"], "debug", ReapMeterDB,
        L["debug_logging_desc"],
        function(v) debugOn = v end)
    addButton(L["row_diagnostics"], L["diag_dump_state"],
        function() if DumpState then DumpState() end end,
        L["diag_dump_state_desc"])
    addButton("", L["diag_dump_cdm"], function()
        if not DumpCDMViewer then return end
        for _, v in ipairs(CDM_VIEWERS) do DumpCDMViewer(v, true) end
    end, L["diag_dump_cdm_desc"])

    Settings.RegisterAddOnCategory(category)
    settingsCategory = category
end

SLASH_REAP1 = "/reap"
SlashCmdList["REAP"] = function()
    if not (Settings and Settings.OpenToCategory and settingsCategory) then
        warn(L["msg_settings_unavailable"])
        return
    end
    Settings.OpenToCategory(settingsCategory:GetID())
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("PLAYER_ENTERING_WORLD")
boot:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
boot:RegisterEvent("TRAIT_CONFIG_UPDATED")
boot:RegisterEvent("PLAYER_REGEN_ENABLED")
boot:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            ReapMeterDB = ReapMeterDB or {}
            LoadSizesFromDB()
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        RegisterSettings()
        if C_Timer and C_Timer.After then
            C_Timer.After(3.0, InstallCDMHook)
        end
    end
    if event == "PLAYER_REGEN_ENABLED" then
        ScheduleCDMCheck(1.0)
        return
    end
    Refresh()
    ScheduleCDMCheck(3.0)
end)

-- ============================================================
-- Diagnostics (defined before the events frame so its closure can call
-- DumpCDMViewer from the deferred Void Ray dump callback).
-- ============================================================

-- Field reads only. Calling Blizzard frame methods here taints CDM.
local function DumpCDMFrameDetails(itemFrame)
    local sections = {}
    for _, field in ipairs({
        "auraInstanceID", "stackCount", "charges", "applications",
    }) do
        local v = rawget(itemFrame, field)
        if v ~= nil then
            sections[#sections + 1] = ("%s=%s"):format(field, secretSafeStr(v))
        end
    end
    if #sections > 0 then
        print(("    details: %s"):format(table.concat(sections, "; ")))
    end
end

function DumpCDMViewer(viewerName, detailed)
    local viewer = _G[viewerName]
    if not viewer then
        print(("|cff88ddff[RM]|r %s viewer: missing"):format(viewerName))
        return
    end
    if not viewer.itemFramePool then
        print(("|cff88ddff[RM]|r %s: no itemFramePool"):format(viewerName))
        return
    end
    print(("|cff88ddff[RM]|r %s active frames:"):format(viewerName))
    local n = 0
    for itemFrame in viewer.itemFramePool:EnumerateActive() do
        n = n + 1
        local cdID
        if itemFrame.GetCooldownID then
            local ok, id = pcall(itemFrame.GetCooldownID, itemFrame)
            if ok then cdID = id end
        end
        local sid, linked
        if cdID and C_CooldownViewer then
            local ok, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cdID)
            if ok and info then
                sid = info.spellID or info.overrideSpellID or info.overrideTooltipSpellID
                linked = info.linkedSpellIDs
            end
        end
        local linkedStr = ""
        if linked then
            local parts = {}
            for _, id in ipairs(linked) do parts[#parts+1] = tostring(id) end
            linkedStr = (", linked={%s}"):format(table.concat(parts, ","))
        end
        print(("  #%d shown=%s cdID=%s sid=%s%s"):format(
            n, tostring(itemFrame:IsShown()), tostring(cdID),
            tostring(sid), linkedStr))
        if detailed then DumpCDMFrameDetails(itemFrame) end
    end
    if n == 0 then
        print("  (no active frames)")
    end
end

function DumpState()
    local mocActive = ReadMoCActive()
    local inVM = IsInVMPhase()
    print(("|cff88ddff[RM]|r DDH=%s inCombat=%s debug=%s"):format(
        tostring(IsDDH()),
        tostring(UnitAffectingCombat and UnitAffectingCombat("player")),
        tostring(debugOn)))
    print(("  phase: %s (Reap -> %s, threshold %d, growth max %d)"):format(
        inVM and L["phase_vm"] or L["phase_build"],
        inVM and L["ability_cs"] or L["ability_vm"],
        inVM and CS_THRESHOLD or VM_THRESHOLD,
        inVM and CS_AURA_MAX  or VM_THRESHOLD))
    print(("  CS aura apps: %s"):format(secretSafeStr(ReadCSApplications())))
    print(("  VM stack apps: %s"):format(secretSafeStr(ReadVMStacks())))
    print(("  SF CDM stacks: %s"):format(secretSafeStr(ReadSFStackFromCDM())))
    print(("  MoC active: %s (Reap cap = %d)"):format(
        tostring(mocActive), mocActive and REAP_CAP_MOC or REAP_CAP_BASE))
    print(("  cached frames: SF=%s, MoC=%s"):format(
        tostring(cdmSFFrame), tostring(cdmMoCFrame)))

    local ok, fury = pcall(UnitPower, "player", FURY_POWER_TYPE)
    local flat = scythesEmbraceKnown and REAP_CAST_FURY or 0
    print(("  fury: %s / %d   ScythesEmbrace=%s   Reap fury=%d+%d*souls"):format(
        ok and secretSafeStr(fury) or "error", VOID_RAY_COST,
        tostring(scythesEmbraceKnown), flat, REAP_SOUL_FURY))

    print(("  ReapMeterDB.cdmBackup=%s"):format(
        ReapMeterDB and (ReapMeterDB.cdmBackup and "saved" or "missing") or "no DB"))
    for _, entry in ipairs(TRACKED_SPELLS) do
        local cdID, currentCat = FindCDMCooldownIDForSpells(entry.spellIDs)
        print(("  %s: cdID=%s currentCat=%s%s"):format(
            entry.label, tostring(cdID),
            cdID and CategoryName(currentCat or -99) or "n/a",
            cdID and IsVisibleCategory(currentCat) and " [visible]" or ""))
    end
end

-- ============================================================
-- Cast/aura events. The pause-on-consume window is always armed; the
-- diagnostic logging is gated on debugOn.
-- ============================================================

local CONSUMING_SPELLS = {
    [REAP_SPELLID]      = true,
    [ERADICATE_SPELLID] = true,
    [CULL_SPELLID]      = true,
}

local DEBUG_LOGGED_CASTS = {
    [VOID_RAY_SPELLID]  = true,
    [REAP_SPELLID]      = true,
    [ERADICATE_SPELLID] = true,
    [CONSUME_SPELLID]   = true,
    [DEVOUR_SPELLID]    = true,
}

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED",     "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_START",         "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_STOP",          "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_FAILED",        "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED",   "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP",  "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_AURA",                    "player")
events:SetScript("OnEvent", function(_, event, unit, arg1, arg2)
    if not IsDDH() then return end

    if event == "UNIT_SPELLCAST_START" then
        local fury = (arg2 == CONSUME_SPELLID and CONSUME_CAST_FURY)
                  or (arg2 == DEVOUR_SPELLID  and DEVOUR_CAST_FURY)
                  or nil
        if fury and activeConsumeFury == 0 then
            activeConsumeFury = fury
            UpdateMeter()
        end
        return
    end

    if event == "UNIT_SPELLCAST_STOP"
       or event == "UNIT_SPELLCAST_FAILED"
       or event == "UNIT_SPELLCAST_INTERRUPTED" then
        if (arg2 == CONSUME_SPELLID or arg2 == DEVOUR_SPELLID)
           and activeConsumeFury ~= 0 then
            activeConsumeFury = 0
            UpdateMeter()
        end
        return
    end

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spellID = arg2  -- payload: (unit, castGUID, spellID)
        if CONSUMING_SPELLS[spellID] then
            pauseUntil = GetTime() + CONSUME_PAUSE_SEC
        end
        if (spellID == CONSUME_SPELLID or spellID == DEVOUR_SPELLID)
           and activeConsumeFury ~= 0 then
            activeConsumeFury = 0
            UpdateMeter()
        end
        if spellID == SOUL_IMMOLATION.spellID then
            soulImmolationEnd = GetTime() + SOUL_IMMOLATION.duration
            UpdateMeter()
        end
        if CS_CAST_SPELL_SET[spellID] then
            SetCSCount(csCastCount + 1)
        end
        if debugOn and DEBUG_LOGGED_CASTS[spellID] then
            dbg("CAST_SUCCESS sid=%s", tostring(spellID))
        end
        return
    end

    if not debugOn then return end

    if event == "UNIT_SPELLCAST_CHANNEL_START" then
        if arg2 == VOID_RAY_SPELLID then
            dbg("VoidRay channel START")
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if arg2 == VOID_RAY_SPELLID then
            dbg("VoidRay channel STOP, dumping CDM in 0.2s")
            C_Timer.After(0.2, function()
                if not debugOn then return end
                for _, v in ipairs(CDM_VIEWERS) do
                    DumpCDMViewer(v, false)
                end
                local moc = FindMoCCDMFrame()
                local sf  = FindSFCDMFrame()
                dbg("post-VoidRay: MoC frame=%s, SF frame=%s",
                    tostring(moc), tostring(sf))
                if moc then
                    dbg("  MoC auraInstanceID=%s",
                        secretSafeStr(rawget(moc, "auraInstanceID")))
                end
            end)
        end
    elseif event == "UNIT_AURA" then
        -- Payload may be (unit, updateInfo) or (unit, isFullUpdate, updateInfo).
        local updateInfo = type(arg1) == "table" and arg1
                        or type(arg2) == "table" and arg2
        if not updateInfo then return end
        local addedN   = updateInfo.addedAuras             and #updateInfo.addedAuras             or 0
        local removedN = updateInfo.removedAuraInstanceIDs and #updateInfo.removedAuraInstanceIDs or 0
        local updatedN = updateInfo.updatedAuraInstanceIDs and #updateInfo.updatedAuraInstanceIDs or 0
        if addedN > 0 or removedN > 0 then
            dbg("UNIT_AURA added=%d removed=%d updated=%d full=%s",
                addedN, removedN, updatedN, tostring(updateInfo.isFullUpdate))
        end
        if updateInfo.addedAuras then
            for _, a in ipairs(updateInfo.addedAuras) do
                dbg("  AURA+ iid=%s sid=%s name=%s helpful=%s fromPP=%s",
                    tostring(a.auraInstanceID), secretSafeStr(a.spellId),
                    secretSafeStr(a.name),
                    tostring(a.isHelpful), tostring(a.isFromPlayerOrPlayerPet))
            end
        end
        if updateInfo.removedAuraInstanceIDs then
            for _, iid in ipairs(updateInfo.removedAuraInstanceIDs) do
                local cachedSFIID  = cdmSFFrame  and rawget(cdmSFFrame,  "auraInstanceID")
                local cachedMoCIID = cdmMoCFrame and rawget(cdmMoCFrame, "auraInstanceID")
                if iid == cachedMoCIID then
                    dbg("  AURA- iid=%s (was MoC)", tostring(iid))
                elseif iid == cachedSFIID then
                    dbg("  AURA- iid=%s (was SF)", tostring(iid))
                end
            end
        end
    end
end)

