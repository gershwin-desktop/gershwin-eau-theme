include $(GNUSTEP_MAKEFILES)/common.make

# Tests of Eau's own (visual) code.  Units that moved to the behavior bundle
# (menu window filter, font substitution, menu scrolling, Menu PID scan) are
# tested in Behaviors/Tests.
TEST_TOOL_NAME = t_AlertPanelScrolling t_ButtonSpaceKey \
	t_ProgressStripes t_ProgressDrawKeepsFocus t_AlertPanelButtonRow t_AlertPanelButtonFont \
	t_SliderDisabled \
	t_RestartableTimer t_EauMetricsChecker t_EauShowcaseSectionRegistry \
	t_EauDrawerGeometry t_ButtonHover t_GrowBoxUnparentedView \
	t_EauDecorationScale t_SegmentInsetGlyph t_ToolbarGradient \
	t_TexturedButtonCorners t_AlertPanelTightButton t_AlertPanelAccessory \
	t_AlertPanelStopsModal \
	t_InactiveToolbarControls t_PopUpFace t_IndicatorFocusRing t_ButtonShadowScroll t_ToolbarItemLabel t_SegmentFillsControl \
	t_SegmentTypingAttributesFreed t_DockProgressSet t_MenuShiftShortcut \
	t_PathControl \
	t_MenuKeyColumn t_SegmentMomentary t_SearchClear

ADDITIONAL_CPPFLAGS += -I$(GNUSTEP_MAKEFILES)/TestFramework

t_AlertPanelScrolling_OBJC_FILES = t_AlertPanelScrolling.m
t_ButtonSpaceKey_OBJC_FILES = t_ButtonSpaceKey.m
t_MenuShiftShortcut_OBJC_FILES = t_MenuShiftShortcut.m
t_MenuKeyColumn_OBJC_FILES = t_MenuKeyColumn.m
t_ProgressStripes_OBJC_FILES = t_ProgressStripes.m
t_ProgressDrawKeepsFocus_OBJC_FILES = t_ProgressDrawKeepsFocus.m
t_AlertPanelButtonRow_OBJC_FILES = t_AlertPanelButtonRow.m
t_AlertPanelButtonFont_OBJC_FILES = t_AlertPanelButtonFont.m
t_AlertPanelTightButton_OBJC_FILES = t_AlertPanelTightButton.m
t_AlertPanelAccessory_OBJC_FILES = t_AlertPanelAccessory.m
t_AlertPanelStopsModal_OBJC_FILES = t_AlertPanelStopsModal.m
t_SliderDisabled_OBJC_FILES = t_SliderDisabled.m
t_RestartableTimer_OBJC_FILES = t_RestartableTimer.m
t_EauMetricsChecker_OBJC_FILES = t_EauMetricsChecker.m
t_EauShowcaseSectionRegistry_OBJC_FILES = t_EauShowcaseSectionRegistry.m
t_EauDecorationScale_OBJC_FILES = t_EauDecorationScale.m
t_EauDrawerGeometry_OBJC_FILES = t_EauDrawerGeometry.m
t_ButtonHover_OBJC_FILES = t_ButtonHover.m
t_GrowBoxUnparentedView_OBJC_FILES = t_GrowBoxUnparentedView.m
t_SegmentInsetGlyph_OBJC_FILES = t_SegmentInsetGlyph.m
t_ToolbarGradient_OBJC_FILES = t_ToolbarGradient.m
t_TexturedButtonCorners_OBJC_FILES = t_TexturedButtonCorners.m
t_InactiveToolbarControls_OBJC_FILES = t_InactiveToolbarControls.m
t_ToolbarItemLabel_OBJC_FILES = t_ToolbarItemLabel.m
t_PopUpFace_OBJC_FILES = t_PopUpFace.m
t_IndicatorFocusRing_OBJC_FILES = t_IndicatorFocusRing.m
t_ButtonShadowScroll_OBJC_FILES = t_ButtonShadowScroll.m
t_SegmentFillsControl_OBJC_FILES = t_SegmentFillsControl.m
t_SegmentMomentary_OBJC_FILES = t_SegmentMomentary.m
t_SearchClear_OBJC_FILES = t_SearchClear.m
t_SegmentTypingAttributesFreed_OBJC_FILES = t_SegmentTypingAttributesFreed.m
t_DockProgressSet_OBJC_FILES = t_DockProgressSet.m
t_PathControl_OBJC_FILES = t_PathControl.m

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/test-tool.make
