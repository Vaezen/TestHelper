<!-- cspell:words Ollama -->
# Path of Building AI Edition — Windows development preview

PoE 1 only. This fork adds a native AI Assistant tab backed by a separate local Python process. The original Path of Building calculation engine remains in charge of statistics. The normal PoB installation is not changed. No API keys are stored by the project.

## Start on Windows

1. Download **PoB-AI-Edition-Windows.zip** from [GitHub Releases](https://github.com/Vaezen/TestHelper/releases/latest), not the automatic source code ZIP.
2. Extract the complete archive into its own folder.
3. Double-click **PoB AI Edition.exe**. Python, Git and Visual Studio Code are not required. Keep its bundled files together.
4. Select Offline test, OpenAI API (separate API key and billing), or Local Ollama (requires a running local model). Provider and model preferences are saved, but the API key is not stored.
5. Launch PoB and open the AI Assistant tab.

## Saved builds and updates

Your default build directory is `%LOCALAPPDATA%\PoB AI Edition\UserData\Builds`. The same UserData directory holds PoB settings and AI provider preferences. Neither ordinary app upgrades nor the update installer replaces this directory. If you previously saved builds using the source preview, copy the XML build files from its `src\Builds` directory into the new Builds directory without overwriting existing files. If you configured a custom build save path, that setting remains in PoB settings.

Press **Update AI** in the AI tab or startup window to check the latest published GitHub release. If newer, confirm downloading it. The launcher verifies the release checksum, extracts a separate version directory and asks you to save your work and close PoB normally. After exit it opens the new version. Previous installed versions remain on disk. Do not delete UserData to uninstall a particular version. Keep your own backup of important builds.

The original PoB installation is not modified. The AI edition disables upstream automatic updates and development auto-save. Cloud mode sends selected build context and prompts to the selected provider; offline test makes no AI requests.

## First smoke test (no account/key)

- Choose offline provider 3.
- Advisor: send /status; verify the displayed build context.
- Editor: send /level 90. Review the plan; the build is unchanged until Apply plan.
- Apply; verify the level and Before/After native stats. The resulting draft is detached from the original save file.
- Undo AI edit; confirm the original level returns in an unsaved draft.
- Save As if you want to keep a draft. Do not overwrite your original build accidentally.

## Example instructions (with an AI provider)

- Advisor: "Why is the physical maximum hit low? Review my current configuration."
- Editor: "Improve damage using my existing main skill, without changing class or removing my defensive gear."
- Architect (start a blank build first): "Create a level 95 Infernal Blow Chieftain for mapping and Expedition. Prioritize defenses and avoid expensive items."

The backend can search exact class, passive node and gem identifiers in the locally loaded PoB data, and propose edits to the level, class, ascendancy, passive tree paths, gem groups, equipment and notes. It cannot execute arbitrary scripts. Apply is explicit, and rejected native actions restore the pre-edit XML snapshot. Before/after statistics come from PoB itself.

## Limits and testing status

This is a development preview, not a validated stable release. Windows integration and real provider behavior require testing. Plans are applied to a detached draft; the AI does not yet run a headless optimization loop or automatically try hundreds of alternatives. After applying, ask another question using the updated PoB stats to refine it. Masteries, cluster jewel socketing, secondary ascendancies, configuration changes, gem socket/link assignment, trade prices, affix legality, and comprehensive gem-support compatibility are not implemented as AI tools. PoB can still be used normally for those features. The conservative point cap assumes up to 23 quest points and may reject some legal builds or permit too many points at early levels; review progression manually. The snapshot undo is session-local and restores the prior build, including discarding subsequent changes in the restored draft. AI-generated gear is a planning estimate, not a proof it can be crafted or purchased. Do not assume a proposed build is viable before reviewing PoB warnings.

## Backend tests

From the repository root, run:

    python -m unittest discover -s ai_backend -p "test_*.py"

The tests cover the protocol, validation, search, and mocked provider behavior without any API key.

## Architecture

- src/Classes/AIAssistantTab.lua: native controls, review/apply/undo, bridge.
- src/Modules/AIActions.lua: game catalog, build context, allowlisted native actions.
- ai_backend/server.py: private file transport, provider calls, catalog queries and plan validation.
- Launch-AI.cmd / Launch-AI.ps1: Windows entry point.

Upstream PoB remains under its original license. This fork is unofficial.
