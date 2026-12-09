import assert from 'node:assert/strict';
import test from 'node:test';
import { interruptedToolOutcome } from '../server/agent/terminal-receipt.mjs';
const base = { ended: { kind: 'completed' }, cards: [{ id:'one', state:'done' }] };
test('successful tool followed by silent completion must pause, never replay', () => {
 const x = interruptedToolOutcome(base);
 assert.deepEqual(x, {schema:1,phase:'paused',reason:'tool-result-without-final-answer',resume:'manual-review',automaticallyReplayTools:false,completedToolCount:1});
 assert.ok(Object.isFrozen(x));
});
test('engine empty-response after successful work is also a paused turn', () => {
 assert.equal(interruptedToolOutcome({...base,ended:{kind:'error',error:{code:'EMPTY_RESPONSE'}}}).phase,'paused');
});
test('keeps user stop, failed or denied tools, visible final and managed goals out of this receipt', () => {
 for (const alt of [{stopping:true},{goalRun:true},{failure:'disconnected'},{wrote:true},
 {cards:[{state:'denied'},{state:'error'}]},{ended:{kind:'aborted'}},{ended:{kind:'max-tokens'}}]){
   assert.equal(interruptedToolOutcome({...base,...alt}),null);
 }
});
