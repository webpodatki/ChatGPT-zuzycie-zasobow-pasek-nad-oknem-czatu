export function normalizeMetrics(state) {
  const buckets = state.rateLimits?.rateLimitsByLimitId || {};
  const rate = buckets.codex || state.rateLimits?.rateLimits || null;
  const tokenGroups = state.accountUsage?.threadUsage?.groups || [];
  const tokenTotals = tokenGroups.reduce((sum, item) => ({ input: sum.input + (item.inputTokens || 0), output: sum.output + (item.outputTokens || 0), total: sum.total + (item.totalTokens || 0), cached: sum.cached + (item.cachedInputTokens || 0) }), { input: 0, output: 0, total: 0, cached: 0 });
  const contextWindow = state.tokenUsage?.modelContextWindow ?? null;
  const currentContext = state.tokenUsage?.total?.totalTokens ?? null;
  return {
    primaryLimit: rate?.primary ? { usedPercent: rate.primary.usedPercent, resetsAt: rate.primary.resetsAt, durationMins: rate.primary.windowDurationMins, source: 'Codex app-server account/rateLimits/read' } : null,
    secondaryLimit: rate?.secondary ? { usedPercent: rate.secondary.usedPercent, resetsAt: rate.secondary.resetsAt, durationMins: rate.secondary.windowDurationMins, source: 'Codex app-server account/rateLimits/read' } : null,
    accountPlan: rate?.planType || null,
    tokenUsage: tokenGroups.length ? { ...tokenTotals, source: 'Codex app-server account/usage/read; szacunek dla aktywnej rozmowy' } : null,
    context: contextWindow && currentContext !== null ? { usedTokens: currentContext, windowTokens: contextWindow, percent: Math.min(100, Math.round(currentContext / contextWindow * 100)), source: 'thread/tokenUsage/updated' } : null
  };
}

export function summarizePlan(plan = []) {
  if (!plan.length) return { state: 'unavailable', label: 'Brak planu zadań', completed: 0, total: 0, percent: null };
  const completed = plan.filter(step => step.status === 'completed').length;
  const active = plan.find(step => step.status === 'inProgress' || step.status === 'in_progress');
  return { state: 'measured', label: active?.step || active?.content || `Krok ${completed + 1} z ${plan.length}`, completed, total: plan.length, percent: Math.round(completed / plan.length * 100) };
}
