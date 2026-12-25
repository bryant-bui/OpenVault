/**
 * Guards Chrome APIs used by an isolated-world content script.
 *
 * Reloading/updating an unpacked extension orphans content scripts that are
 * already running in open tabs. Their DOM listeners, timers and observers keep
 * running, but Chrome APIs can then throw synchronously ("Extension context
 * invalidated") or reject. A `.catch()` attached after `sendMessage(...)`
 * cannot catch that synchronous throw, so every API entry point goes through
 * this guard instead. The first invalidation signal shuts the old script down
 * once; later calls become harmless no-ops returning null.
 */

export interface ContentChromeLike {
  runtime?: {
    id?: string;
    sendMessage?: (message: unknown) => Promise<unknown>;
    getURL?: (path: string) => string;
    onMessage?: {
      addListener?: (
        listener: (
          message: unknown,
          sender: unknown,
          sendResponse: (response?: unknown) => void,
        ) => boolean | void,
      ) => void;
    };
  };
  storage?: {
    local?: {
      get?: (keys: string[]) => Promise<Record<string, unknown>>;
    };
    onChanged?: {
      addListener?: (
        listener: (changes: Record<string, unknown>, area: string) => void,
      ) => void;
    };
  };
  i18n?: {
    getUILanguage?: () => string;
  };
}

export interface ContentRuntimeGuard {
  isAlive(): boolean;
  isInvalidated(): boolean;
  runtimeId(): string | null;
  uiLanguage(): string;
  getURL(path: string): string | null;
  sendMessage<T>(message: unknown): Promise<T | null>;
  storageGet(keys: string[]): Promise<Record<string, unknown> | null>;
  addStorageChangedListener(
    listener: (changes: Record<string, unknown>, area: string) => void,
  ): boolean;
  addRuntimeMessageListener(
    listener: (
      message: unknown,
      sender: unknown,
      sendResponse: (response?: unknown) => void,
    ) => boolean | void,
  ): boolean;
}

export function isExtensionContextInvalidated(error: unknown): boolean {
  const message =
    error instanceof Error
      ? error.message
      : typeof error === "string"
        ? error
        : "";
  return /extension context invalidated|context invalidated/i.test(message);
}

export function createContentRuntimeGuard(options: {
  getChrome: () => ContentChromeLike | null | undefined;
  onInvalidated: () => void;
}): ContentRuntimeGuard {
  let invalidated = false;

  const invalidate = (): void => {
    if (invalidated) return;
    invalidated = true;
    try {
      options.onInvalidated();
    } catch {
      // Shutdown is best-effort; never surface a second error while the
      // extension context is already gone.
    }
  };

  const chromeApi = (): ContentChromeLike | null => {
    if (invalidated) return null;
    try {
      return options.getChrome() ?? null;
    } catch (error) {
      if (isExtensionContextInvalidated(error)) invalidate();
      return null;
    }
  };

  const isAlive = (): boolean => {
    if (invalidated) return false;
    try {
      const id = chromeApi()?.runtime?.id;
      if (typeof id === "string" && id.length > 0) return true;
    } catch (error) {
      if (!isExtensionContextInvalidated(error)) return false;
    }
    // An orphaned content script loses chrome.runtime.id after the
    // extension is reloaded/updated, even before the next API call throws.
    invalidate();
    return false;
  };

  const handleError = (error: unknown): null => {
    if (isExtensionContextInvalidated(error)) invalidate();
    return null;
  };

  return {
    isAlive,
    isInvalidated: () => invalidated,

    runtimeId(): string | null {
      if (!isAlive()) return null;
      try {
        return chromeApi()?.runtime?.id ?? null;
      } catch (error) {
        return handleError(error);
      }
    },

    uiLanguage(): string {
      if (!isAlive()) return "";
      try {
        return chromeApi()?.i18n?.getUILanguage?.() ?? "";
      } catch (error) {
        handleError(error);
        return "";
      }
    },

    getURL(path: string): string | null {
      if (!isAlive()) return null;
      try {
        return chromeApi()?.runtime?.getURL?.(path) ?? null;
      } catch (error) {
        return handleError(error);
      }
    },

    async sendMessage<T>(message: unknown): Promise<T | null> {
      if (!isAlive()) return null;
      try {
        const sendMessage = chromeApi()?.runtime?.sendMessage;
        if (!sendMessage) return null;
        return (await sendMessage(message)) as T;
      } catch (error) {
        // Covers both the synchronous invalidated-context throw and a
        // rejected promise from a worker that disappeared mid-request.
        return handleError(error);
      }
    },

    async storageGet(
      keys: string[],
    ): Promise<Record<string, unknown> | null> {
      if (!isAlive()) return null;
      try {
        const get = chromeApi()?.storage?.local?.get;
        if (!get) return null;
        return await get(keys);
      } catch (error) {
        return handleError(error);
      }
    },

    addStorageChangedListener(listener): boolean {
      if (!isAlive()) return false;
      try {
        const addListener = chromeApi()?.storage?.onChanged?.addListener;
        if (!addListener) return false;
        addListener((changes, area) => {
          if (!isAlive()) return;
          listener(changes, area);
        });
        return true;
      } catch (error) {
        handleError(error);
        return false;
      }
    },

    addRuntimeMessageListener(listener): boolean {
      if (!isAlive()) return false;
      try {
        const addListener = chromeApi()?.runtime?.onMessage?.addListener;
        if (!addListener) return false;
        addListener((message, sender, sendResponse) => {
          if (!isAlive()) return false;
          return listener(message, sender, sendResponse);
        });
        return true;
      } catch (error) {
        handleError(error);
        return false;
      }
    },
  };
}
