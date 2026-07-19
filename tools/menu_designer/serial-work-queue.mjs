// Keeps writes and generator runs in request order. A failed job must not
// prevent the next Studio request from running.
export class SerialWorkQueue {
  #tail = Promise.resolve();
  #pending = 0;

  enqueue(work) {
    this.#pending += 1;
    const position = this.#pending;

    const run = async () => {
      try {
        return {
          value: await work(),
          queue: {
            position,
            waited: position > 1
          }
        };
      } finally {
        this.#pending -= 1;
      }
    };

    const job = this.#tail.then(run, run);
    // Keep the chain alive after an error so a bad preview cannot block a
    // subsequent explicit generate request.
    this.#tail = job.then(() => undefined, () => undefined);
    return job;
  }
}
