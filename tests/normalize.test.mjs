import test from 'node:test';
import assert from 'node:assert/strict';
import { normalizeMetrics, summarizePlan } from '../src/normalize.mjs';

test('normalizuje rzeczywiste limity konta i stan kontekstu',()=>{
  const metrics=normalizeMetrics({rateLimits:{rateLimitsByLimitId:{codex:{primary:{usedPercent:47,resetsAt:1900000000,windowDurationMins:300},secondary:{usedPercent:24,resetsAt:1900500000,windowDurationMins:10080}}}},tokenUsage:{modelContextWindow:100000,total:{totalTokens:25000}},accountUsage:{threadUsage:{groups:[{inputTokens:9000,outputTokens:1000,totalTokens:10000,cachedInputTokens:3000}]}}});
  assert.equal(metrics.primaryLimit.usedPercent,47);assert.equal(metrics.secondaryLimit.durationMins,10080);assert.equal(metrics.context.percent,25);assert.equal(metrics.tokenUsage.total,10000);
});
test('nie zmyśla dostępności gdy serwer nie zwrócił pomiarów',()=>{const metrics=normalizeMetrics({});assert.equal(metrics.primaryLimit,null);assert.equal(metrics.context,null);assert.equal(metrics.tokenUsage,null);});
test('procent planu pochodzi wyłącznie ze statusów jawnych kroków',()=>{assert.deepEqual(summarizePlan([{step:'A',status:'completed'},{step:'B',status:'inProgress'}]),{state:'measured',label:'B',completed:1,total:2,percent:50});assert.equal(summarizePlan([]).percent,null);});
