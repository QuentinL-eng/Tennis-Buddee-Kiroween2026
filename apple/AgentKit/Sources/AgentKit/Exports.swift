// AgentKit is the app's one door to the coach (structure.md: App depends on AgentKit, AgentKit on agent). The
// generated tool types (ToolCall, ToolStroke, CoachModelPin, ...) are part of AgentKit's API, so they are
// re-exported here instead of the app importing agent/generated directly.
@_exported import AgentTools
