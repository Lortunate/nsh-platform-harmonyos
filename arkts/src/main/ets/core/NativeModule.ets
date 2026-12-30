const NATIVE_LIBRARY_NAME = "libnsh_platform_harmonyos.so";
const RESERVED_EXPORT_NAMES: string[] = [
  "constructor",
  "prototype",
  "__proto__",
  "default",
];

let cachedNativeModule: Record<string, Object> | undefined = undefined;

function isValidExportSymbol(symbol: string): boolean {
  if (symbol.length === 0) {
    return false;
  }
  for (let i = 0; i < symbol.length; i++) {
    const code = symbol.charCodeAt(i);
    const isAlpha = (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code === 95;
    const isDigit = code >= 48 && code <= 57;
    if (i === 0 ? !isAlpha : !isAlpha && !isDigit) {
      return false;
    }
  }
  return true;
}

function isInternalNshSymbol(symbol: string): boolean {
  if (symbol === "nsh") {
    return true;
  }
  if (!symbol.startsWith("nsh") || symbol.length <= 3) {
    return false;
  }
  const next = symbol.charCodeAt(3);
  return next === 95 || (next >= 65 && next <= 90);
}

function readOwnExport(mod: Record<string, Object>, symbol: string): Object | undefined {
  if (!Object.keys(mod).includes(symbol)) {
    return undefined;
  }
  return mod[symbol];
}

function asExportRecord(value: Object | null | undefined): Record<string, Object> | undefined {
  if (value === undefined || value === null || typeof value !== "object") {
    return undefined;
  }
  return value as Record<string, Object>;
}

function unwrapLoadedNativeModule(
  directCandidate: Object | null | undefined,
  defaultCandidate: Object | null | undefined,
  probeSymbol: string,
): Record<string, Object> | undefined {
  const direct = asExportRecord(directCandidate);
  if (direct !== undefined && typeof readOwnExport(direct, probeSymbol) === "function") {
    return direct;
  }
  const unwrapped = asExportRecord(defaultCandidate);
  if (unwrapped !== undefined && typeof readOwnExport(unwrapped, probeSymbol) === "function") {
    return unwrapped;
  }
  return undefined;
}

function loadAndValidateModule(
  probeSymbol: string,
  missingMessage?: string,
): Record<string, Object> {
  if (cachedNativeModule !== undefined) {
    if (typeof readOwnExport(cachedNativeModule, probeSymbol) === "function") {
      return cachedNativeModule;
    }
    throw new Error(
      missingMessage ?? `${NATIVE_LIBRARY_NAME} does not export ${probeSymbol}`,
    );
  }
  let loaded: ESObject;
  try {
    loaded = loadNativeModule(NATIVE_LIBRARY_NAME);
  } catch (error) {
    throw new Error(`${NATIVE_LIBRARY_NAME} failed to load: ${String(error)}`);
  }
  const defaultExport: ESObject = loaded?.default;
  const resolved = unwrapLoadedNativeModule(
    loaded as Object | null | undefined,
    defaultExport as Object | null | undefined,
    probeSymbol,
  );
  if (resolved === undefined) {
    throw new Error(
      missingMessage ?? `${NATIVE_LIBRARY_NAME} does not export ${probeSymbol}`,
    );
  }
  cachedNativeModule = resolved;
  return resolved;
}

/** Internal loader shared by `@nsh/harmonyos` host modules. */
export function loadNativeHostModule(
  requiredSymbol: string,
  missingMessage?: string,
): Object {
  return loadAndValidateModule(requiredSymbol, missingMessage);
}

/** Internal best-effort loader shared by optional `@nsh/harmonyos` feature modules. */
export function tryLoadNativeHostModule(requiredSymbol: string): Object | undefined {
  try {
    return loadAndValidateModule(requiredSymbol);
  } catch (error) {
    console.warn(`NSH native module load failed (${requiredSymbol}): ${String(error)}`);
    return undefined;
  }
}

function loadValidatedExportsForLookup(): Record<string, Object> | undefined {
  if (cachedNativeModule !== undefined) {
    return cachedNativeModule;
  }
  let loaded: ESObject;
  try {
    loaded = loadNativeModule(NATIVE_LIBRARY_NAME);
  } catch (error) {
    console.warn(`NSH native module load failed: ${String(error)}`);
    return undefined;
  }
  const defaultExport: ESObject = loaded?.default;
  const directCandidate = loaded as Object | null | undefined;
  const defaultCandidate = defaultExport as Object | null | undefined;
  const resolved =
    unwrapLoadedNativeModule(directCandidate, defaultCandidate, "nshRegisterSessionBinder") ??
    unwrapLoadedNativeModule(directCandidate, defaultCandidate, "getCapabilities");
  if (resolved === undefined) {
    console.warn(`${NATIVE_LIBRARY_NAME} did not resolve to a valid Native Shell module`);
    return undefined;
  }
  cachedNativeModule = resolved;
  return resolved;
}

/**
 * Resolve a custom `#[napi]` function exported from the app's linked
 * `libnsh_platform_harmonyos.so` library.
 *
 * Internal NSH host ABI symbols (`nsh`, `nsh_*`, `nsh[A-Z]*`) and
 * prototype/reserved names are rejected while third-party `nshm*` crate
 * exports remain accessible to both standalone hooks and embedded hosts.
 */
export function resolveNativeExport<T>(symbol: string): T | undefined {
  if (
    typeof symbol !== "string" ||
    !isValidExportSymbol(symbol) ||
    isInternalNshSymbol(symbol) ||
    RESERVED_EXPORT_NAMES.includes(symbol)
  ) {
    return undefined;
  }
  try {
    const mod = loadValidatedExportsForLookup();
    if (mod === undefined) {
      return undefined;
    }
    const value = readOwnExport(mod, symbol);
    if (typeof value !== "function") {
      return undefined;
    }
    const fn: ESObject = value;
    return fn as T;
  } catch (error) {
    console.warn(`NSH native export lookup for "${symbol}" failed: ${String(error)}`);
    return undefined;
  }
}
