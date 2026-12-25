//#region src/features/customSurfaces/surfaceErrors.ts
function surfaceError(code, message) {
	return {
		severity: "error",
		domain: "custom_surface",
		code,
		message,
		details: {}
	};
}
var SurfaceSdkError = class extends Error {
	applicationError;
	constructor(applicationError) {
		super(applicationError.message);
		this.name = "SurfaceSdkError";
		this.applicationError = applicationError;
	}
};

//#endregion
//#region src/features/customSurfaces/surfaceProtocol.ts
const SURFACE_PROTOCOL_VERSION = 1;
const SURFACE_MAX_MESSAGE_BYTES = 256 * 1024;
function isSurfaceBootstrapMessageV1(value) {
	if (!isRecord(value) || value.type !== "hexmod.surface.bootstrap" || !isRecord(value.payload)) return false;
	const payload = value.payload;
	return payload.protocolVersion === 1 && Array.isArray(payload.supportedProtocolVersions) && payload.supportedProtocolVersions.every((version) => Number.isInteger(version)) && isNonEmptyString(payload.surfaceInstanceId) && isNonEmptyString(payload.packageId) && isNonEmptyString(payload.packageVersion) && isNonEmptyString(payload.surfaceId) && isSurfaceEnvironmentV1(payload.environment) && isCapabilityRecord(payload.capabilities);
}
function isSurfaceEnvironmentV1(value) {
	return isRecord(value) && (value.theme === "dark" || value.theme === "light") && isNonEmptyString(value.locale) && typeof value.reducedMotion === "boolean" && (value.placement === "compact" || value.placement === "panel" || value.placement === "app") && (value.platform === "desktop" || value.platform === "web" || value.platform === "mobile");
}
function isCapabilityRecord(value) {
	return isRecord(value) && Object.entries(value).every(([binding, capability]) => isNonEmptyString(binding) && isRecord(capability) && (capability.type === "command" || capability.type === "query" || capability.type === "viewModel"));
}
function isRecord(value) {
	return typeof value === "object" && value !== null && !Array.isArray(value);
}
function isNonEmptyString(value) {
	return typeof value === "string" && value.length > 0;
}

//#endregion
//#region src/features/customSurfaces/surfaceSdkClient.ts
var SurfaceSdkClient = class {
	port;
	capabilities;
	pending = /* @__PURE__ */ new Map();
	feedListeners = /* @__PURE__ */ new Map();
	lifecycleListeners = /* @__PURE__ */ new Set();
	environmentListeners = /* @__PURE__ */ new Set();
	environmentSnapshot;
	lifecycleState = "active";
	requestSequence = 0;
	constructor(port, bootstrap) {
		this.port = port;
		this.capabilities = bootstrap.capabilities;
		this.environmentSnapshot = bootstrap.environment;
		this.port.addEventListener("message", this.handleMessage);
		this.port.start();
	}
	lifecycle = {
		ready: () => this.post("surface.ready", {}),
		setDirty: (isDirty) => this.post("lifecycle.setDirty", { isDirty }),
		onStateChange: (listener) => {
			this.lifecycleListeners.add(listener);
			return () => this.lifecycleListeners.delete(listener);
		}
	};
	commands = {
		execute: (binding, argumentsValue) => this.request("command.execute", binding, argumentsValue),
		isAvailable: (binding) => this.capabilities[binding]?.type === "command" && this.lifecycleState === "active"
	};
	queries = { execute: (binding, argumentsValue, options = {}) => {
		const requestId = this.nextRequestId();
		const promise = this.createPending(requestId);
		const abort = () => {
			this.post("query.cancel", {}, requestId);
			this.rejectPending(requestId, surfaceError("query_cancelled", "The custom surface query was cancelled."));
		};
		if (options.signal?.aborted) abort();
		else options.signal?.addEventListener("abort", abort, { once: true });
		if (!options.signal?.aborted) this.post("query.execute", {
			binding,
			arguments: argumentsValue
		}, requestId);
		return promise.finally(() => options.signal?.removeEventListener("abort", abort));
	} };
	viewModels = { subscribe: (binding, listener) => {
		const requestId = this.nextRequestId();
		this.feedListeners.set(requestId, listener);
		this.post("feed.subscribe", { binding }, requestId);
		return () => {
			if (!this.feedListeners.delete(requestId)) return;
			this.post("feed.unsubscribe", {}, requestId);
		};
	} };
	environment = {
		getSnapshot: () => this.environmentSnapshot,
		subscribe: (listener) => {
			this.environmentListeners.add(listener);
			return () => this.environmentListeners.delete(listener);
		}
	};
	errors = { report: (_error, context) => {
		this.post("surface.reportError", { context });
	} };
	dispose() {
		const error = surfaceError("sdk_disposed", "The custom surface SDK was disposed.");
		for (const requestId of this.pending.keys()) this.rejectPending(requestId, error);
		this.feedListeners.clear();
		this.lifecycleListeners.clear();
		this.environmentListeners.clear();
		this.port.removeEventListener("message", this.handleMessage);
		this.port.close();
	}
	request(type, binding, argumentsValue) {
		const requestId = this.nextRequestId();
		const promise = this.createPending(requestId);
		this.post(type, {
			binding,
			arguments: argumentsValue
		}, requestId);
		return promise;
	}
	createPending(requestId) {
		return new Promise((resolve, reject) => {
			this.pending.set(requestId, {
				resolve: (value) => resolve(value),
				reject
			});
		});
	}
	handleMessage = (event) => {
		const message = event.data;
		if (!message || message.protocolVersion !== 1) return;
		switch (message.type) {
			case "request.succeeded": {
				if (!message.requestId) return;
				const request = this.pending.get(message.requestId);
				if (!request) return;
				this.pending.delete(message.requestId);
				request.resolve(message.payload.result);
				return;
			}
			case "request.failed":
				if (message.requestId) this.rejectPending(message.requestId, message.payload.error);
				return;
			case "feed.updated":
				if (message.requestId) this.feedListeners.get(message.requestId)?.(message.payload.value, message.payload.revision);
				return;
			case "lifecycle.changed":
				this.lifecycleState = message.payload.state;
				for (const listener of this.lifecycleListeners) listener(this.lifecycleState);
				return;
			case "environment.changed":
				this.environmentSnapshot = message.payload;
				for (const listener of this.environmentListeners) listener(this.environmentSnapshot);
				return;
		}
	};
	rejectPending(requestId, error) {
		const request = this.pending.get(requestId);
		if (!request) return;
		this.pending.delete(requestId);
		request.reject(new SurfaceSdkError(error));
	}
	nextRequestId() {
		this.requestSequence += 1;
		return `surface-request-${this.requestSequence}`;
	}
	post(type, payload, requestId) {
		this.port.postMessage({
			protocolVersion: 1,
			type,
			requestId,
			payload
		});
	}
};

//#endregion
export { SURFACE_PROTOCOL_VERSION, SurfaceSdkClient, SurfaceSdkError, isSurfaceBootstrapMessageV1 };