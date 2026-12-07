/// Salt (g) to sodium (mg) per 100 g. Salt is 40% sodium by mass, so
/// sodium = salt / 2.5. ONT stores sodium in mg per 100 g.
double saltToSodiumMgPer100(double saltG) => saltG / 2.5 * 1000;

/// The inverse: sodium in mg per 100 g to salt in g per 100 g.
double sodiumMgPer100ToSalt(double sodiumMg) => sodiumMg * 2.5 / 1000;
