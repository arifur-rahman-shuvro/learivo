/** The bytes of a file or blob (with a fallback for browsers without Blob.arrayBuffer). */
export function readBuffer(blob: Blob): Promise<ArrayBuffer> {
  if (typeof blob.arrayBuffer === "function") return blob.arrayBuffer();
  return new Promise((resolve, reject) => {
    const r = new FileReader();
    r.onload = () => resolve(r.result as ArrayBuffer);
    r.onerror = () => reject(r.error ?? new Error("Could not read the file."));
    r.readAsArrayBuffer(blob);
  });
}
