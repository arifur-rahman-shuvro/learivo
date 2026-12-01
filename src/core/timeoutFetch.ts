/** How long one request to the database may take before it counts as a dropped connection. */
export const REQUEST_TIMEOUT_MS = 30_000;

/**
 * A fetch that gives up after a while. Without it a connection that stalls, rather than fails,
 * leaves a screen loading forever. The failure reads as a network problem, so waiting changes
 * stay on the device and the student sees the usual "connection dropped" message.
 */
export function timeoutFetch(
  base: typeof fetch = (...a) => fetch(...a),
  ms = REQUEST_TIMEOUT_MS,
): typeof fetch {
  return async (input, init) => {
    const timer = new AbortController();
    const outer = init?.signal;
    let timedOut = false;
    const onOuter = () => timer.abort();
    if (outer?.aborted) timer.abort();
    else outer?.addEventListener("abort", onOuter, { once: true });
    const t = setTimeout(() => {
      timedOut = true;
      timer.abort();
    }, ms);
    try {
      return await base(input, { ...init, signal: timer.signal });
    } catch (e) {
      if (timedOut) throw new TypeError("Request timed out", { cause: e });
      throw e;
    } finally {
      clearTimeout(t);
      outer?.removeEventListener("abort", onOuter);
    }
  };
}
