<!-- cspell:words Ollama -->
# Path of Building AI Edition — 0.1 development preview

PoE 1 only. This fork adds a native AI Assistant tab backed by a separate local Python process. The original Path of Building calculation engine remains in charge of statistics. The normal PoB installation is not changed. No API keys are stored by the project.

## Start on Windows

1. Download the complete ZIP of the **ai-edition** branch (Code > Download ZIP). Extract to a separate folder. Do not extract over your existing PoB installation.
2. Install Python 3.10+ if needed, including the Python launcher. No pip packages are required.
3. Double-click **Launch-AI.cmd** at the root of the extracted folder.
4. Choose OpenAI (a separate API key and usage billing are required), a running local Ollama installation with an installed model, or offline smoke-test mode.
5. Open the **AI Assistant** tab in PoB. Select Advisor, Editor or Architect. Type a request and press Send.

The launcher starts a private file-based bridge, runs the original PoB runtime from the checkout, and removes the bridge when PoB exits. Cloud mode sends the selected prompt, current build summary, statistics, configuration and requested catalog search results to the provider; local mode sends them to Ollama on localhost. The original PoB installation and its user data are not used by this checkout. AI Edition disables PoB development auto-save and normal automatic updates. Keep your own copies of important builds.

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
