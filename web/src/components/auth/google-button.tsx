"use client";

import { useTheme } from "next-themes";
import Script from "next/script";
import {
  useCallback,
  useEffect,
  useRef,
  useState,
  useSyncExternalStore,
  type ReactNode,
} from "react";

import {
  GOOGLE_SCRIPT_SRC,
  googleClientId,
  type GoogleButtonText,
} from "@/lib/google";

const GOOGLE_BUTTON_MAX_WIDTH = 400;

function subscribe() {
  return () => {};
}

function useGoogleClientId(): string | null {
  return useSyncExternalStore(
    subscribe,
    () => googleClientId(window.location.origin),
    () => null,
  );
}

type GoogleButtonProps = {
  onCredential: (credential: string) => void;
  text?: GoogleButtonText;
  children?: ReactNode;
};

export function GoogleButton({
  onCredential,
  text = "continue_with",
  children,
}: GoogleButtonProps) {
  const clientId = useGoogleClientId();
  const { resolvedTheme } = useTheme();
  const [failed, setFailed] = useState(false);
  const container = useRef<HTMLDivElement>(null);
  const onCredentialRef = useRef(onCredential);

  useEffect(() => {
    onCredentialRef.current = onCredential;
  }, [onCredential]);

  const render = useCallback(() => {
    const id = window.google?.accounts.id;
    if (!clientId || !id || !container.current) return;
    id.initialize({
      client_id: clientId,
      callback: ({ credential }) => onCredentialRef.current(credential),
      use_fedcm_for_button: true,
    });
    id.renderButton(container.current, {
      type: "standard",
      theme: resolvedTheme === "dark" ? "filled_black" : "outline",
      size: "large",
      text,
      shape: "rectangular",
      width: Math.min(container.current.clientWidth, GOOGLE_BUTTON_MAX_WIDTH),
    });
  }, [clientId, resolvedTheme, text]);

  useEffect(render, [render]);

  if (!clientId || failed) return null;

  return (
    <>
      <Script
        src={GOOGLE_SCRIPT_SRC}
        strategy="afterInteractive"
        onReady={render}
        onError={() => setFailed(true)}
      />
      <div
        ref={container}
        className="flex min-h-10 justify-center scheme-light"
      />
      {children}
    </>
  );
}
