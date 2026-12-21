// parameter of the action recordResult: what the background job found out about one cheque
@EndUserText.label: 'Outcome of the migration of a cheque'
define abstract entity ZA_BoEItemResult
{
  ItemStatus         : zboe_item_status;
  AccountingDocument : zboe_document;
  FiscalYear         : zboe_fiscal_year;
}
