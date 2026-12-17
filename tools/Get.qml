import QtQuick

// AI tool claude-usage.get: how much of the Claude plan's 5-hour and weekly limits is left.
QtObject {
  required property var api
  function run(args, reply) {
    const s = api.state;
    s.aiRefresh(() => {
      if (!s.hasData) { reply({ error: s.aiProblem() }); return; }
      reply({ data: s.aiSummary() });
    });
  }
}
