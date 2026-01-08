import 'package:vietqr_core/vietqr_core.dart';

SupportedBank bankFromBinOrName({String? bin, String? name}) {
  final b = (bin ?? '').trim();
  final n = (name ?? '').trim().toLowerCase().replaceAll(' ', '');
  switch (b) {
    case '970436': return SupportedBank.vietcombank;
    case '970418': return SupportedBank.bidv;
    case '970415': return SupportedBank.vietinbank;
    case '970405': return SupportedBank.agribank;
    case '970407': return SupportedBank.techcombank;
    case '970403': return SupportedBank.sacombank;
    case '970423': return SupportedBank.tpbank;
    case '970422': return SupportedBank.mbbank;
    case '970432': return SupportedBank.vpbank;
    case '970416': return SupportedBank.acb;
    case '970437': return SupportedBank.hdbank;
    case '970441': return SupportedBank.vib;
    case '970448': return SupportedBank.ocb;
    case '970440': return SupportedBank.seabank;
  }
  switch (n) {
    case 'vietcombank': return SupportedBank.vietcombank;
    case 'bidv': return SupportedBank.bidv;
    case 'vietinbank': return SupportedBank.vietinbank;
    case 'agribank': return SupportedBank.agribank;
    case 'techcombank': return SupportedBank.techcombank;
    case 'sacombank': return SupportedBank.sacombank;
    case 'tpbank': return SupportedBank.tpbank;
    case 'mbbank': return SupportedBank.mbbank;
    case 'vpbank': return SupportedBank.vpbank;
    case 'acb': return SupportedBank.acb;
    case 'hdbank': return SupportedBank.hdbank;
    case 'vib': return SupportedBank.vib;
    case 'ocb': return SupportedBank.ocb;
    case 'seabank': return SupportedBank.seabank;
    default: return SupportedBank.vietcombank;
  }
}
