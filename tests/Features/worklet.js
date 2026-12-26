registerProcessor("tone", class extends AudioWorkletProcessor {
	process(_, outputs) { for (const channel of outputs[0]) channel.fill(0.25); return true; }
});
