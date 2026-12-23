import Foundation

// Fixed, reviewable allergy rules. Same table as web/lib/allergy.js: keep the two in sync.
// Not exhaustive: a pharmacist or doctor has the final say.
enum Allergy {
    static let rules: [(String, [String])] = [
        ("penicillin", ["penicillin", "amoxicillin", "ampicillin", "co-amoxiclav", "amoxiclav", "augmentin", "cloxacillin", "dicloxacillin", "piperacillin", "oxacillin"]),
        ("sulfa", ["cotrimoxazole", "co-trimoxazole", "sulfamethoxazole", "bactrim", "sulfasalazine"]),
        ("aspirin", ["aspirin", "acetylsalicylic"]),
        ("nsaid", ["ibuprofen", "mefenamic", "naproxen", "diclofenac", "celecoxib", "ketorolac"]),
    ]

    /// A warning if the medicine name matches a listed allergy, else nil.
    static func warning(med: String, allergies: String?, who: String) -> String? {
        let name = med.lowercased(), listed = (allergies ?? "").lowercased()
        for (allergy, drugs) in rules where listed.contains(allergy) && drugs.contains(where: { name.contains($0) }) {
            return "Allergy alert: \(who) is listed as allergic to \(allergy), and \(med) is in that group. Ask the doctor before giving it."
        }
        return nil
    }
}
