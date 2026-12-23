// Fixed, reviewable allergy rules. Not exhaustive: a pharmacist or doctor has the final say.
const RULES = {
  penicillin: ["penicillin", "amoxicillin", "ampicillin", "co-amoxiclav", "amoxiclav", "augmentin", "cloxacillin", "dicloxacillin", "piperacillin", "oxacillin"],
  sulfa: ["cotrimoxazole", "co-trimoxazole", "sulfamethoxazole", "bactrim", "sulfasalazine"],
  aspirin: ["aspirin", "acetylsalicylic"],
  nsaid: ["ibuprofen", "mefenamic", "naproxen", "diclofenac", "celecoxib", "ketorolac"],
};

/** Returns a warning string if the medicine name matches a listed allergy, else null. */
export function allergyWarning(medName, allergies, who = "This person") {
  const name = String(medName || "").toLowerCase();
  const listed = String(allergies || "").toLowerCase();
  for (const [allergy, drugs] of Object.entries(RULES)) {
    if (listed.includes(allergy) && drugs.some((d) => name.includes(d))) {
      return `Allergy alert: ${who} is listed as allergic to ${allergy}, and ${medName} is in that group. Ask the doctor before giving it.`;
    }
  }
  return null;
}
