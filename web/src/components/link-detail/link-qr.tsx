"use client";

import { Download } from "lucide-react";
import Image from "next/image";
import { useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import type { Link } from "@/lib/api/hooks";
import { downloadQrPng, downloadQrSvg, qrPath } from "@/lib/qr";

export const QR_DOWNLOAD_FAILED_MESSAGE =
  "Couldn't download the QR code. Try again.";

export function LinkQr({ link }: { link: Link }) {
  const [downloading, setDownloading] = useState(false);

  async function download(save: (code: string) => Promise<void>) {
    setDownloading(true);
    try {
      await save(link.code);
    } catch {
      toast.error(QR_DOWNLOAD_FAILED_MESSAGE);
    } finally {
      setDownloading(false);
    }
  }

  return (
    <div className="flex flex-wrap items-end gap-4">
      <Image
        src={qrPath(link.code)}
        unoptimized
        alt={`QR code for ${link.short_url}`}
        width={160}
        height={160}
        className="rounded-lg bg-white p-2 ring-1 ring-foreground/10"
      />
      <div className="flex gap-2">
        <Button
          variant="outline"
          disabled={downloading}
          onClick={() => void download(downloadQrSvg)}
        >
          <Download aria-hidden="true" />
          SVG
        </Button>
        <Button
          variant="outline"
          disabled={downloading}
          onClick={() => void download(downloadQrPng)}
        >
          <Download aria-hidden="true" />
          PNG
        </Button>
      </div>
    </div>
  );
}
