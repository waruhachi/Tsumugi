// Runs in every page before its own scripts while Tsumugi's WebKit can't run on iOS 17. It adds functions that iOS 17.0 to 17.6 may lack and that websites call without checking. What the page already has is left alone.
(() => {
	'use strict';

	const add = (target, name, value) => {
		if (target && !(name in target)) Object.defineProperty(target, name, { value, writable: true, enumerable: false, configurable: true });
	};

	const needsFunction = value => {
		if (typeof value !== 'function') throw new TypeError(`${String(value)} is not a function`);
	};

	// The methods are written this way so that they can't be called with "new" and have the right names.
	const { withResolvers, try: promiseTry } = {
		withResolvers() {
			let resolve, reject;
			const promise = new this((yes, no) => {
				resolve = yes;
				reject = no;
			});
			return { promise, resolve, reject };
		},
		try(callback, ...values) {
			return new this(resolve => resolve(callback(...values)));
		},
	};
	add(Promise, 'withResolvers', withResolvers);
	add(Promise, 'try', promiseTry);

	const { objectGroupBy, mapGroupBy } = {
		objectGroupBy(items, callback) {
			needsFunction(callback);
			const groups = Object.create(null);
			let index = 0;
			for (const item of items) {
				const key = callback(item, index++);
				const name = typeof key === 'symbol' ? key : `${key}`;
				if (name in groups) groups[name].push(item);
				else groups[name] = [item];
			}
			return groups;
		},
		mapGroupBy(items, callback) {
			needsFunction(callback);
			const groups = new Map();
			let index = 0;
			for (const item of items) {
				const key = callback(item, index++);
				if (groups.has(key)) groups.get(key).push(item);
				else groups.set(key, [item]);
			}
			return groups;
		},
	};
	add(Object, 'groupBy', objectGroupBy);
	add(Map, 'groupBy', mapGroupBy);

	const { parse } = {
		parse(url, base) {
			try {
				return new URL(url, base);
			} catch {
				return null;
			}
		},
	};
	add(globalThis.URL, 'parse', parse);

	const { any } = {
		any(signals) {
			const all = [...signals];
			const controller = new AbortController();
			const aborted = all.find(signal => signal.aborted);
			if (aborted) {
				controller.abort(aborted.reason);
				return controller.signal;
			}

			const stop = event => {
				for (const signal of all) signal.removeEventListener('abort', stop);
				controller.abort(event.target.reason);
			};
			for (const signal of all) signal.addEventListener('abort', stop);
			return controller.signal;
		},
	};
	add(globalThis.AbortSignal, 'any', any);

	const { bytes } = {
		async bytes() {
			return new Uint8Array(await this.arrayBuffer());
		},
	};
	for (const type of [globalThis.Blob, globalThis.Request, globalThis.Response]) add(type?.prototype, 'bytes', bytes);

	if (globalThis.Element) {
		const { checkVisibility } = {
			checkVisibility(options = {}) {
				if (!this.isConnected) return false;

				const own = getComputedStyle(this);
				if (own.display === 'contents') return false;
				if ((options.checkVisibilityCSS || options.visibilityProperty) && own.visibility !== 'visible') return false;

				for (let element = this, child = null; element; child = element, element = element.assignedSlot ?? element.parentElement ?? element.getRootNode().host) {
					const style = getComputedStyle(element);
					if (style.display === 'none') return false;
					if ((options.checkOpacity || options.opacityProperty) && Number(style.opacity) === 0) return false;
					if (!child) continue;

					if (style.contentVisibility === 'hidden') return false;
					// A closed <details> only shows its first <summary>.
					if (element.localName === 'details' && !element.open && child !== element.querySelector(':scope > summary')) return false;
				}
				return true;
			},
		};
		add(Element.prototype, 'checkVisibility', checkVisibility);
	}

	if (globalThis.window && !('requestIdleCallback' in globalThis)) {
		const { requestIdleCallback, cancelIdleCallback } = {
			requestIdleCallback(callback) {
				needsFunction(callback);
				return setTimeout(() => {
					const start = performance.now();
					callback({ didTimeout: false, timeRemaining: () => Math.max(0, 50 - (performance.now() - start)) });
				}, 1);
			},
			cancelIdleCallback(id) {
				clearTimeout(id);
			},
		};
		add(globalThis, 'requestIdleCallback', requestIdleCallback);
		add(globalThis, 'cancelIdleCallback', cancelIdleCallback);
	}

	const { escape, isError } = {
		escape(text) {
			if (typeof text !== 'string') throw new TypeError('RegExp.escape needs a string');
			const hex = (code, size) => code.toString(16).padStart(size, '0');
			return Array.from(text, (letter, index) => {
				if (!index && /[0-9A-Za-z]/.test(letter)) return `\\x${hex(letter.charCodeAt(0), 2)}`;
				if (/[\^$\\.*+?()[\]{}|/]/.test(letter)) return `\\${letter}`;
				const control = '\t\n\v\f\r'.indexOf(letter);
				if (control >= 0) return `\\${'tnvfr'[control]}`;
				if (!/[,\-=<>#&!%:;@~'`"\s]/.test(letter) && !/^[\uD800-\uDFFF]$/.test(letter)) return letter;
				const code = letter.charCodeAt(0);
				return code < 256 ? `\\x${hex(code, 2)}` : `\\u${hex(code, 4)}`;
			}).join('');
		},
		isError(value) {
			return Object.prototype.toString.call(value) === '[object Error]' || (typeof DOMException === 'function' && value instanceof DOMException);
		},
	};
	add(RegExp, 'escape', escape);
	add(Error, 'isError', isError);

	const { getOrInsert, getOrInsertComputed } = {
		getOrInsert(key, value) {
			if (!this.has(key)) this.set(key, value);
			return this.get(key);
		},
		getOrInsertComputed(key, callback) {
			needsFunction(callback);
			if (!this.has(key)) this.set(key, callback(key));
			return this.get(key);
		},
	};
	for (const type of [Map, WeakMap]) {
		add(type.prototype, 'getOrInsert', getOrInsert);
		add(type.prototype, 'getOrInsertComputed', getOrInsertComputed);
	}

	const { fromHex, toHex, fromBase64, toBase64 } = {
		fromHex(text) {
			if (typeof text !== 'string') throw new TypeError('fromHex needs a string');
			if (text.length % 2 || /[^0-9a-f]/i.test(text)) throw new SyntaxError('Not a hex string');
			return Uint8Array.from({ length: text.length / 2 }, (_, index) => parseInt(text.slice(index * 2, index * 2 + 2), 16));
		},
		toHex() {
			return Array.from(this, byte => byte.toString(16).padStart(2, '0')).join('');
		},
		fromBase64(text, { alphabet = 'base64' } = {}) {
			if (typeof text !== 'string') throw new TypeError('fromBase64 needs a string');
			if (/[-_]/.test(text) && alphabet === 'base64') throw new SyntaxError('Not a base64 string');
			if (/[+/]/.test(text) && alphabet === 'base64url') throw new SyntaxError('Not a base64url string');
			try {
				return Uint8Array.from(atob(text.replace(/-/g, '+').replace(/_/g, '/')), letter => letter.charCodeAt(0));
			} catch {
				throw new SyntaxError('Not a base64 string');
			}
		},
		toBase64({ alphabet = 'base64', omitPadding = false } = {}) {
			let text = '';
			for (let start = 0; start < this.length; start += 0x8000) text += String.fromCharCode(...this.subarray(start, start + 0x8000));
			text = btoa(text);
			if (alphabet === 'base64url') text = text.replace(/\+/g, '-').replace(/\//g, '_');
			return omitPadding ? text.replace(/=+$/, '') : text;
		},
	};
	add(Uint8Array, 'fromHex', fromHex);
	add(Uint8Array.prototype, 'toHex', toHex);
	if (globalThis.atob) {
		add(Uint8Array, 'fromBase64', fromBase64);
		add(Uint8Array.prototype, 'toBase64', toBase64);
	}

	// "for await" over a response's body.
	if (globalThis.ReadableStream && !(Symbol.asyncIterator in ReadableStream.prototype)) {
		const { values } = {
			values({ preventCancel = false } = {}) {
				const reader = this.getReader();
				let ended = false;
				return {
					async next() {
						if (ended) return { value: undefined, done: true };
						try {
							const result = await reader.read();
							if (result.done) {
								ended = true;
								reader.releaseLock();
							}
							return result;
						} catch (error) {
							ended = true;
							reader.releaseLock();
							throw error;
						}
					},
					async return(value) {
						if (!ended) {
							ended = true;
							const cancelled = preventCancel ? undefined : reader.cancel(value);
							reader.releaseLock();
							await cancelled;
						}
						return { value, done: true };
					},
					[Symbol.asyncIterator]() {
						return this;
					},
				};
			},
		};
		add(ReadableStream.prototype, 'values', values);
		add(ReadableStream.prototype, Symbol.asyncIterator, values);
	}

	if (globalThis.Document) {
		const { setHTMLUnsafe, parseHTMLUnsafe, requestClose, startViewTransition } = {
			setHTMLUnsafe(html) {
				this.innerHTML = html;
			},
			parseHTMLUnsafe(html) {
				return new DOMParser().parseFromString(html, 'text/html');
			},
			requestClose(value) {
				if (this.open && this.dispatchEvent(new Event('cancel', { cancelable: true }))) this.close(value);
			},
			// The page changes at once, without the animation. Some sites don't open without this.
			startViewTransition(change) {
				const update = typeof change === 'function' ? change : change?.update;
				const updateCallbackDone = new Promise(resolve => requestAnimationFrame(resolve)).then(() => update?.()).then(() => undefined);
				const finished = updateCallbackDone.then(() => undefined);
				const ready = updateCallbackDone.then(() => undefined);
				for (const promise of [finished, ready]) promise.catch(() => {});
				return { updateCallbackDone, ready, finished, types: new Set(change?.types ?? []), skipTransition() {} };
			},
		};
		add(Element.prototype, 'setHTMLUnsafe', setHTMLUnsafe);
		add(globalThis.ShadowRoot?.prototype, 'setHTMLUnsafe', setHTMLUnsafe);
		add(Document, 'parseHTMLUnsafe', parseHTMLUnsafe);
		add(globalThis.HTMLDialogElement?.prototype, 'requestClose', requestClose);
		add(Document.prototype, 'startViewTransition', startViewTransition);
	}

	// Older versions refuse names such as "@click" that they accept in a page's HTML. Newer ones take them in scripts too, and some sites build their tables that way.
	const refusesNames = () => {
		try {
			document.createAttribute('@a');
			return false;
		} catch {
			return true;
		}
	};
	if (globalThis.Document && refusesNames()) {
		const parse = html => {
			const template = createElement.call(document, 'template');
			template.innerHTML = html;
			return template.content.firstChild;
		};
		const isAttributeName = name => name !== '' && !/[\0\t\n\f\r />=]/.test(name);
		const isElementName = name => /^[a-z][^\0\t\n\f\r />]*$/i.test(name);
		// The HTML reader accepts these names, so it makes the attribute.
		const makeAttribute = name => {
			const element = parse(`<p ${name}></p>`);
			const attribute = element.attributes[0];
			element.removeAttributeNode(attribute);
			return attribute;
		};
		const isRefusal = (error, allowed) => error?.name === 'InvalidCharacterError' && allowed;
		const change = (target, name, make) => {
			const original = target[name];
			Object.defineProperty(target, name, { ...Object.getOwnPropertyDescriptor(target, name), value: make(original) });
			return original;
		};

		const createElement = change(Document.prototype, 'createElement', original => ({
			createElement(name, ...options) {
				try {
					return original.call(this, name, ...options);
				} catch (error) {
					if (!isRefusal(error, isElementName(`${name}`))) throw error;
					return this.adoptNode(parse(`<${name}></${name}>`));
				}
			},
		}).createElement);

		change(Document.prototype, 'createAttribute', original => ({
			createAttribute(name) {
				try {
					return original.call(this, name);
				} catch (error) {
					if (!isRefusal(error, isAttributeName(`${name}`))) throw error;
					return makeAttribute(`${name}`);
				}
			},
		}).createAttribute);

		change(Element.prototype, 'setAttribute', original => ({
			setAttribute(name, value) {
				try {
					return original.apply(this, arguments);
				} catch (error) {
					if (!isRefusal(error, isAttributeName(`${name}`))) throw error;
				}
				const present = this.getAttributeNode(name);
				const attribute = present ?? makeAttribute(`${name}`);
				attribute.value = value;
				if (!present) this.setAttributeNode(attribute);
			},
		}).setAttribute);

		change(Element.prototype, 'toggleAttribute', original => ({
			toggleAttribute(name, ...force) {
				try {
					return original.call(this, name, ...force);
				} catch (error) {
					if (!isRefusal(error, isAttributeName(`${name}`))) throw error;
				}
				const present = this.hasAttribute(name);
				const wanted = force[0] === undefined ? !present : Boolean(force[0]);
				if (wanted && !present) this.setAttributeNode(makeAttribute(`${name}`));
				if (!wanted && present) this.removeAttribute(name);
				return wanted;
			},
		}).toggleAttribute);
	}

	const iterators = Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]()));
	const count = value => {
		const number = Number(value);
		if (Number.isNaN(number) || Math.trunc(number) < 0) throw new RangeError(`${String(value)} must be positive`);
		return Math.trunc(number);
	};
	// Goes on where the iterator is, and closes it when the loop ends early.
	const rest = iterator => {
		const { next } = iterator;
		return {
			[Symbol.iterator]: () => ({
				next: () => next.call(iterator),
				return: value => {
					iterator.return?.();
					return { value, done: true };
				},
			}),
		};
	};
	const run = {
		*map(items, callback) {
			let index = 0;
			for (const item of items) yield callback(item, index++);
		},
		*filter(items, callback) {
			let index = 0;
			for (const item of items) if (callback(item, index++)) yield item;
		},
		*take(items, left) {
			if (!left) {
				items[Symbol.iterator]().return();
				return;
			}
			for (const item of items) {
				yield item;
				if (!--left) return;
			}
		},
		*drop(items, left) {
			for (const item of items) {
				if (left) left--;
				else yield item;
			}
		},
		*flatMap(items, callback) {
			let index = 0;
			for (const item of items) {
				const inner = callback(item, index++);
				if (Object(inner) !== inner) throw new TypeError(`${String(inner)} is not an object`);
				yield* inner[Symbol.iterator] ? inner : rest(inner);
			}
		},
	};
	const helpers = {
		map(callback) {
			needsFunction(callback);
			return run.map(rest(this), callback);
		},
		filter(callback) {
			needsFunction(callback);
			return run.filter(rest(this), callback);
		},
		take(limit) {
			return run.take(rest(this), count(limit));
		},
		drop(limit) {
			return run.drop(rest(this), count(limit));
		},
		flatMap(callback) {
			needsFunction(callback);
			return run.flatMap(rest(this), callback);
		},
		reduce(callback, ...initial) {
			needsFunction(callback);
			let index = 0, started = initial.length > 0, result = initial[0];
			for (const item of rest(this)) {
				result = started ? callback(result, item, index) : item;
				started = true;
				index++;
			}
			if (!started) throw new TypeError('Reduce of empty iterator with no initial value');
			return result;
		},
		toArray() {
			return [...rest(this)];
		},
		forEach(callback) {
			needsFunction(callback);
			let index = 0;
			for (const item of rest(this)) callback(item, index++);
		},
		some(callback) {
			needsFunction(callback);
			let index = 0;
			for (const item of rest(this)) if (callback(item, index++)) return true;
			return false;
		},
		every(callback) {
			needsFunction(callback);
			let index = 0;
			for (const item of rest(this)) if (!callback(item, index++)) return false;
			return true;
		},
		find(callback) {
			needsFunction(callback);
			let index = 0;
			for (const item of rest(this)) if (callback(item, index++)) return item;
			return undefined;
		},
	};
	for (const name of Object.keys(helpers)) add(iterators, name, helpers[name]);

	if (!('Iterator' in globalThis)) {
		const Iterator = function Iterator() {
			if (!new.target || new.target === Iterator) throw new TypeError('Iterator is an abstract class');
		};
		Object.defineProperty(Iterator, 'prototype', { value: iterators, writable: false });
		add(globalThis, 'Iterator', Iterator);
		const { from } = {
			from(value) {
				const iterator = value[Symbol.iterator] ? value[Symbol.iterator]() : value;
				return iterators.isPrototypeOf(iterator) ? iterator : run.drop(rest(iterator), 0);
			},
		};
		add(Iterator, 'from', from);
	}
})();
