import Foundation

/// Texto traduzido para o idioma do Mac (Resources/<idioma>.lproj/Localizable.strings).
/// A chave é o próprio texto em português; sem tradução, ele aparece como está.
/// Só formata quando há valores (`%@`), então um "%" literal numa frase não quebra nada.
func L(_ key: String, _ args: CVarArg...) -> String {
    let text = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    return args.isEmpty ? text : String(format: text, arguments: args)
}
