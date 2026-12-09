/** A tool-only completion is not proof that the requested task succeeded. */
export function interruptedToolOutcome({ ended, wrote, cards, stopping, goalRun, failure }) {
  if (wrote || stopping || goalRun || failure) return null;
  if (ended?.kind !== 'completed' && !(ended?.kind === 'error' && ended.error?.code === 'EMPTY_RESPONSE')) return null;
  const completed = (Array.isArray(cards) ? cards : []).filter(card => card?.state === 'done');
  if (!completed.length) return null;
  return Object.freeze({ schema: 1, phase: 'paused', reason: 'tool-result-without-final-answer',
    resume: 'manual-review', automaticallyReplayTools: false, completedToolCount: completed.length });
}
