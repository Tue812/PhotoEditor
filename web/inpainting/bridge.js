(() => {
  const workerUrl = new URL("worker.js", document.currentScript.src);
  let worker;
  let nextId = 0;
  const pending = new Map();

  window.lumieInpaint = (input, url, sha256) => {
    if (!worker) {
      worker = new Worker(workerUrl);
      worker.onmessage = ({ data: { id, output, error } }) => {
        const request = pending.get(id);
        pending.delete(id);
        if (error) request.reject(new Error(error));
        else request.resolve(output);
      };
      worker.onerror = (event) => {
        for (const request of pending.values()) {
          request.reject(new Error(event.message || "Inpainting worker failed"));
        }
        pending.clear();
        worker.terminate();
        worker = null;
      };
    }

    return new Promise((resolve, reject) => {
      const id = nextId++;
      pending.set(id, { resolve, reject });
      worker.postMessage({ id, input, url, sha256 });
    });
  };
})();
