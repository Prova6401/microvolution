// Indirizzo pubblico del punto di appoggio (microvolution-relay.pages.dev): passa tutto al Worker, che non ha un indirizzo suo.
export default { fetch: (req, env) => env.RELAY.fetch(req) };
