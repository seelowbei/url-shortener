"use client";

import { useId } from "react";
import { toast } from "sonner";

import { Label } from "@/components/ui/label";
import { Switch } from "@/components/ui/switch";
import { useUpdateLink, type Link, type LinkUpdate } from "@/lib/api/hooks";
import { apiErrorMessage } from "@/lib/form-errors";

function successMessage(change: LinkUpdate) {
  if (change.analytics_enabled !== undefined)
    return change.analytics_enabled ? "Analytics on." : "Analytics off.";
  return change.disabled ? "Link disabled." : "Link enabled.";
}

export function LinkSettings({ link }: { link: Link }) {
  const updateLink = useUpdateLink(link.code);

  function update(change: LinkUpdate) {
    updateLink.mutate(change, {
      onSuccess: () => toast.success(successMessage(change)),
      onError: (error) => toast.error(apiErrorMessage(error)),
    });
  }

  return (
    <div className="flex flex-col gap-4">
      <SettingSwitch
        label="Redirect visitors"
        description="When off, the short link shows a not-found page."
        checked={link.status !== "disabled"}
        onCheckedChange={(checked) => update({ disabled: !checked })}
      />
      <SettingSwitch
        label="Analytics"
        description="When on, clicks are recorded for the analytics below. When off, nothing is tracked."
        checked={link.analytics_enabled}
        onCheckedChange={(checked) => update({ analytics_enabled: checked })}
      />
    </div>
  );
}

function SettingSwitch({
  label,
  description,
  checked,
  onCheckedChange,
}: {
  label: string;
  description: string;
  checked: boolean;
  onCheckedChange: (checked: boolean) => void;
}) {
  const id = useId();
  return (
    <div className="flex items-start justify-between gap-4">
      <div className="flex flex-col gap-1">
        <Label htmlFor={id}>{label}</Label>
        <p id={`${id}-description`} className="text-sm text-muted-foreground">
          {description}
        </p>
      </div>
      <Switch
        id={id}
        checked={checked}
        onCheckedChange={onCheckedChange}
        aria-describedby={`${id}-description`}
      />
    </div>
  );
}
