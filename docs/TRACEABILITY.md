# Requirements, screens and tests

Requirement numbers come from the project specification. Test files: `backend/test/` (A = accounts, O = orders, M = matching), `backend/forecast/test_forecast.py` (F), `ResQLink-Showcase/test/` (App, Layout).

## Functional requirements
| | Requirement | Where to see it | Automated tests |
|---|---|---|---|
| FR01 | Accounts, roles, verification, suspension | App sign-in and profile; Admin → Members | A "accounts", "suspension"; App "session" |
| FR02 | Blood bank verification | Admin → Blood banks; bank profile | A "bank verification" |
| FR03 | Stock, search and ranking | Bank → Inventory, Update stock; App → Find blood | A "stock and search"; App "compares banks" |
| FR04 | Donor matching | App and Hospital → Donor requests | M "donor matching" |
| FR05 | Donor offers | App, donor home | M "donor matching"; App "a donor accepts" |
| FR06 | Ambulance request and dispatch | App → Ambulance; driver home | M "ambulance dispatch"; App "requests an ambulance" |
| FR07 | Live tracking | App trip screen; Hospital → Incoming ambulances; Admin → Cases | M "trip tracking", "same arrival time"; App "positions recorded offline" |
| FR08 | Orders, payment and receipt | App → Order; Bank → Online orders | O "payments", "fulfilment"; App "pays in the test gateway" |
| FR09 | Refund and reconciliation | Bank → Payments | O "fulfilment and refunds", "payments" |
| FR10 | Administration, audit and reports | Admin portal | A "suspension"; pages opened in a browser |
| FR11 | Assistant | App → Assistant | M "assistant"; App "an urgent question" |
| FR12 | Demand forecast | Bank → Forecast; Admin → Demand forecast | F; M "forecast input" |

## Acceptance checks
| | Check | Evidence |
|---|---|---|
| N01 | No one can read another person's order | O "access (N01)" |
| N02 | Two buyers cannot get the same last unit | O "stock holds (N02)" |
| N03 | A repeated payment notice changes nothing | O "payments (N03)" |
| N04 | Tracking survives a lost connection | M "trip tracking", "same arrival time"; App "positions recorded offline", "sharing resumes by itself"; `npm run demo:drive -- --drop` |
| N05 | Every order step is recorded | O "fulfilment (N05)"; Admin → Cases |
| N06 | Screens fit small phones and large text | Layout: every screen at 360 px, 360 px with 200% text, and 412 px |
| N07 | The forecast is compared with a baseline | F "beats repeating the last period"; both errors are shown on the forecast page |
