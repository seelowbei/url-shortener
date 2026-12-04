export const QR_PNG_SIZE = 1024;

export function qrPath(code: string) {
  return `/api/links/${encodeURIComponent(code)}/qr.svg`;
}

async function fetchQrSvg(code: string) {
  const response = await fetch(qrPath(code));
  if (!response.ok)
    throw new Error(`QR request failed with ${response.status}`);
  return response.text();
}

function sizedSvg(svg: string, size: number) {
  const document = new DOMParser().parseFromString(svg, "image/svg+xml");
  const root = document.documentElement;
  root.setAttribute("width", String(size));
  root.setAttribute("height", String(size));
  return new XMLSerializer().serializeToString(document);
}

function saveBlob(blob: Blob, filename: string) {
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = filename;
  anchor.click();
  URL.revokeObjectURL(url);
}

export async function downloadQrSvg(code: string) {
  const svg = await fetchQrSvg(code);
  saveBlob(new Blob([svg], { type: "image/svg+xml" }), `${code}-qr.svg`);
}

export async function downloadQrPng(code: string) {
  const svg = sizedSvg(await fetchQrSvg(code), QR_PNG_SIZE);
  const url = URL.createObjectURL(new Blob([svg], { type: "image/svg+xml" }));
  try {
    const image = new Image();
    image.src = url;
    await image.decode();
    const canvas = document.createElement("canvas");
    canvas.width = QR_PNG_SIZE;
    canvas.height = QR_PNG_SIZE;
    const context = canvas.getContext("2d");
    if (!context) throw new Error("Canvas is not available");
    context.fillStyle = "#ffffff";
    context.fillRect(0, 0, QR_PNG_SIZE, QR_PNG_SIZE);
    context.drawImage(image, 0, 0, QR_PNG_SIZE, QR_PNG_SIZE);
    const png = await new Promise<Blob | null>((resolve) =>
      canvas.toBlob(resolve, "image/png"),
    );
    if (!png) throw new Error("PNG export failed");
    saveBlob(png, `${code}-qr.png`);
  } finally {
    URL.revokeObjectURL(url);
  }
}
