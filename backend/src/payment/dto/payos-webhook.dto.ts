  export class PayOSWebhookDataDto {
    orderCode: number;
    amount: number;
    description: string;
    accountNumber: string;
    reference: string;
    transactionDateTime: string;
    currency: string;
    paymentLinkId: string;
    code: string;
    desc: string;
  }

  export class PayOSWebhookDto {
    code: string;
    desc: string;
    data: PayOSWebhookDataDto;
    signature: string;
  }

