const runtime = "https://cdn.jsdelivr.net/npm/onnxruntime-web@1.22.0/dist/";
const side = 512;
let session;
let loadedHash;

async function loadModel(url, sha256) {
  if (!self.ort) importScripts(runtime + "ort.wasm.min.js");
  ort.env.wasm.wasmPaths = runtime;
  ort.env.wasm.numThreads = self.crossOriginIsolated
    ? Math.max(1, Math.min(4, navigator.hardwareConcurrency || 1))
    : 1;

  const cache = await self.caches?.open("lumie-inpainting").catch(() => null);
  const cached = await cache?.match(url);
  const response = cached || await fetch(url, { signal: AbortSignal.timeout(120000) });
  if (!response.ok) throw new Error(`Model download failed (HTTP ${response.status})`);
  const bytes = await response.arrayBuffer();
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  const actual = Array.from(new Uint8Array(digest), (b) =>
    b.toString(16).padStart(2, "0")).join("");
  if (sha256 !== actual) {
    await cache?.delete(url);
    throw new Error("Model checksum mismatch");
  }
  if (!cached) {
    await cache?.put(url, new Response(bytes)).catch(() => {});
  }

  const loaded = await ort.InferenceSession.create(bytes, {
    executionProviders: ["wasm"],
  });
  await session?.release();
  session = loaded;
  loadedHash = sha256;
}

// Serialize inference so the session and the WebAssembly heap can be reused.
let queue = Promise.resolve();
self.onmessage = ({ data: { id, input, url, sha256 } }) => {
  queue = queue.then(async () => {
    try {
      if (loadedHash !== sha256) await loadModel(url, sha256);
      const tensor = new ort.Tensor("float32", input, [1, 4, side, side]);
      try {
        const { output } = await session.run({ input: tensor });
        try {
          const pixels = output.data.slice();
          self.postMessage({ id, output: pixels }, [pixels.buffer]);
        } finally {
          output.dispose();
        }
      } finally {
        tensor.dispose();
      }
    } catch (error) {
      self.postMessage({ id, error: String(error) });
    }
  });
};
