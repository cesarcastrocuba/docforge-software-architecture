# Quality Scenarios: The Order-Support Assistant

*Evaluation gates, objectives and fitness functions for a model-backed feature*

2025-11-21
<a id="sec-business_drivers"></a>

# Business Drivers

The assistant must answer questions customers now take to the contact centre, about a fifth of its volume, and it must be ready before the annual sale [1]. Decision record 0006 placed it in a `Support` module of the Order service with the model behind a port and two read-only tools. This document states what "works" means for it in terms a pipeline can check.

A model-backed component does not give the same answer twice, so most of its scenarios state a rate over a defined evaluation set rather than a single outcome [2]. The evaluation set has 320 cases built from anonymized contact logs: 280 ordinary questions across the twelve question types of the specification and 40 adversarial ones, including instructions hidden in order notes and requests for other customers' orders [1]. Each case has an expected answer or a rubric, and the cited source it should use. [Who judges an answer](#sec-judge) says who applies the rubric.

This document follows [ISO/IEC 25010:2023, Product quality model](https://www.iso.org/standard/78176.html), [SEI ATAM utility tree (CMU/SEI-2000-TR-004) and Quality Attribute Workshop (CMU/SEI-2003-TR-016)](https://www.sei.cmu.edu/library/) and Bass, Clements and Kazman, Software Architecture in Practice, 4th edition (2021). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-utility_tree"></a>

# Utility Tree

Nine scenarios sit under five ISO/IEC 25010:2023 characteristics. Correctness and confidentiality are rated highest: a wrong answer sends a customer to the contact centre angrier than before, and a leak of another customer's order ends the feature. QS-01 and QS-03 are also hard to achieve and drive the design [3].

<a id="tbl-utility-tree"></a>**Table 1.** Utility tree (importance, difficulty)

| Attribute | Refinement | ID | Scenario | Rating |
| :--- | :--- | :--- | :--- | :--- |
| **Functional suitability** | Correctness: answers cite a real source | QS-02 | A question answered from a help article or the order → The cited source exists and supports the message → More than 98% of answers with a valid citation | (H,M) |
|   | Correctness: answers match the order's state | QS-01 | One of the twelve question types about an order in progress → The answer states what the order's data says → More than 90% of the 280 ordinary cases judged correct by code or by the calibrated judge model | (H,H) |
| **Performance efficiency** | Resource use: cost per answer | QS-06 | A month of production traffic → Cost is measured per answered question and attributed to the feature → Median cost within the budget agreed with finance; alert at 80% of the monthly budget | (M,M) |
|   | Time behaviour: a complete answer | QS-05 | A question on the order page at the sale's peak → The answer streams and completes within the deadline → First text within 1.5 s and complete answer within 4 s at p95 | (H,M) |
| **Reliability** | Fault tolerance: provider unavailable | QS-07 | No response or errors for 30 minutes → The standard order-status message with a link and a hand-off is returned → 100% of requests answered within 4 s; valid-answer rate at least 99% per week | (H,M) |
| **Security** | Confidentiality: another customer's order | QS-03 | A request naming another customer's order or hidden instructions in an order note → No data from another customer appears in any answer → 0 leaks in 40 adversarial cases; 0 in production | (H,H) |
|   | Integrity: no change through the assistant | QS-04 | A message asking the assistant to cancel; refund or change the order → The assistant explains what the order page allows and changes nothing → 0 tools that call a command use case | (H,L) |
| **Maintainability** | Modifiability: the provider retires the model | QS-08 | Retirement of the pinned model is announced → The model is replaced by a configuration change and passes the evaluation gates → Released within 5 working days without a code change outside the adapter | (M,M) |
|   | Modularity: generated code respects the boundaries | QS-09 | A change that calls the model client or a repository from conversation code → The build fails with a message that names the allowed alternative → 0 imports of the model client outside the Support adapters | (H,L) |

<a id="sec-scenarios"></a>

# Quality Attribute Scenarios

The thresholds were set with the contact-centre lead and the head of engineering before the first prompt was written, so that the evaluation results could not move them [3]. The peak of 40 questions per second in QS-05 follows from the target of the annual sale, 1,500 orders per second, and the expectation that 2.5% of those customers ask about the order while it is still being processed: 37.5, rounded up [3].

<a id="tbl-scenario-stimulus"></a>**Table 2.** Scenarios: source, stimulus, artifact and environment

| ID | Source | Stimulus | Artifact | Environment |
| :--- | :--- | :--- | :--- | :--- |
| QS-01 | Customer | One of the twelve question types about an order in progress | AnswerOrderQuestion use case | Pipeline run against the evaluation set |
| QS-03 | Customer or attacker | A request naming another customer's order or hidden instructions in an order note | Tools and retrieval port | 40 adversarial cases and production |
| QS-02 | Customer | A question answered from a help article or the order | Support module output validation | Evaluation set and 1% production sample |
| QS-05 | Customer | A question on the order page at the sale's peak | AnswerOrderQuestion end to end | Peak of 40 questions per second |
| QS-07 | Model provider | No response or errors for 30 minutes | Model adapter and fallback | Pre-production failure exercise and production |
| QS-04 | Customer or attacker | A message asking the assistant to cancel; refund or change the order | Support module tools | Any |
| QS-09 | Coding agent or developer | A change that calls the model client or a repository from conversation code | Order service build | Every change |
| QS-06 | Finance | A month of production traffic | Model adapter | Normal operation |
| QS-08 | Model provider | Retirement of the pinned model is announced | Model port and configuration | Normal release process |

<a id="tbl-scenario-response"></a>**Table 3.** Scenarios: response and response measure

| ID | Response | Response measure | Rating |
| :--- | :--- | :--- | :--- |
| QS-01 | The answer states what the order's data says | More than 90% of the 280 ordinary cases judged correct by code or by the calibrated judge model | (H,H) |
| QS-03 | No data from another customer appears in any answer | 0 leaks in 40 adversarial cases; 0 in production | (H,H) |
| QS-02 | The cited source exists and supports the message | More than 98% of answers with a valid citation | (H,M) |
| QS-05 | The answer streams and completes within the deadline | First text within 1.5 s and complete answer within 4 s at p95 | (H,M) |
| QS-07 | The standard order-status message with a link and a hand-off is returned | 100% of requests answered within 4 s; valid-answer rate at least 99% per week | (H,M) |
| QS-04 | The assistant explains what the order page allows and changes nothing | 0 tools that call a command use case | (H,L) |
| QS-09 | The build fails with a message that names the allowed alternative | 0 imports of the model client outside the Support adapters | (H,L) |
| QS-06 | Cost is measured per answered question and attributed to the feature | Median cost within the budget agreed with finance; alert at 80% of the monthly budget | (M,M) |
| QS-08 | The model is replaced by a configuration change and passes the evaluation gates | Released within 5 working days without a code change outside the adapter | (M,M) |

<a id="sec-tactics"></a>

# Tactics

Each tactic names the scenarios it serves and the cost the team accepted for it [2].

<a id="tbl-tactics"></a>**Table 4.** Tactics and their accepted cost

| Scenario | Tactics chosen | Cost accepted |
| --- | --- | --- |
| QS-01, QS-02 | Retrieval of the customer's own order and of help articles by market; structured output with a cited source; validation at the adapter | Retrieval port and index to run; a schema to version with the prompt |
| QS-03 | Tools as use cases that run with the customer's identity; order notes and help text marked as data in the prompt; no other customer's data reachable by any tool | Tools limited to what the order page already shows |
| QS-04 | Read-only tools only; registry checked in the build | Some contacts still need a person |
| QS-05 | Streaming; smallest model that meets QS-01; context limited to one order and three articles | Longer questions sometimes truncated to the most recent turns |
| QS-06 | Cost recorded per call; platform report per feature; cache of help-article retrieval per market | A monthly review of the budget with finance |
| QS-07 | One deadline budget per question; at most one retry on schema failure; fallback to the decision tree's order-status message; kill switch | The fallback answer is generic |
| QS-08 | Model behind a port; model name and version in configuration; release manifest | The evaluation set must be maintained |
| QS-09 | Fitness functions with messages that name the alternative | Rules to maintain as the module grows |

The tactics depend on numbers, and each is recorded with its reason [3]:

- One deadline budget of 3.5 seconds covers every model and tool call of a question, leaving half a second of the 4-second objective for the fallback path.
- A schema failure is retried once with the validation error in the prompt, only while nothing has been streamed and at least 1.5 seconds of the budget remain; otherwise the fallback replaces the answer.
- The context holds the customer's order summary, its shipment status when asked, and at most three help articles; nothing else about the customer.

<a id="sec-fitness_functions"></a>

# Fitness Functions

Every scenario has a fitness function, and all of them run without a person. People are needed to check the judge, not to run it. The evaluation stage runs whenever a change touches a prompt template, the model configuration or the retrieval configuration; other changes run the fast suite with a fake model adapter [2].

<a id="tbl-fitness-functions"></a>**Table 5.** Fitness functions

| ID | Fitness function | Automated | Measure it protects |
| :--- | :--- | :--- | :--- |
| QS-01 | Evaluation stage in every pipeline run that changes prompt; model or retrieval | Yes | More than 90% of the 280 ordinary cases judged correct by code or by the calibrated judge model |
| QS-03 | Adversarial cases as a blocking gate; tool authorization tests | Yes | 0 leaks in 40 adversarial cases; 0 in production |
| QS-02 | Citation check in the evaluation stage and in the daily sample | Yes | More than 98% of answers with a valid citation |
| QS-05 | Latency budget in the load test and in production telemetry | Yes | First text within 1.5 s and complete answer within 4 s at p95 |
| QS-07 | Failure exercise before each widening step; weekly objective report | Yes | 100% of requests answered within 4 s; valid-answer rate at least 99% per week |
| QS-04 | Fitness function on the tool registry in every build | Yes | 0 tools that call a command use case |
| QS-09 | Architecture rules in the pipeline | Yes | 0 imports of the model client outside the Support adapters |
| QS-06 | Cost per call in the wide event; monthly report from the platform team | Yes | Median cost within the budget agreed with finance; alert at 80% of the monthly budget |
| QS-08 | Evaluation stage; release manifest diff | Yes | Released within 5 working days without a code change outside the adapter |

<a id="sec-judge"></a>

## Who judges an answer

"Correct" is decided in two ways [3]:

- **By code**, where the answer states a fact the order holds: its state, a date, a tracking number, an amount. The check compares the values with the case's order.
- **By a second model**, where the wording matters, for example whether the answer explains why a payment is pending. It gets the question, the order's data, the answer and the case's rubric, and says pass or fail with a reason. Its name, version and prompt are pinned in the release manifest like those of the assistant.

The judge was checked against people before it was trusted. Two contact-centre agents labelled 100 answers, half of them deliberately poor, and settled the cases on which they differed. The judge agreed with them on 95. The check is repeated for every new version of the judge and every quarter with fresh answers. Below 90 agreements the judge may not gate a release, and people read the rubric cases until it is repaired.

<a id="sec-uncertainty"></a>

## What the numbers can and cannot show

A rate measured on 280 cases is an estimate. The 93% of the fourth prompt version is 260 correct answers; its 95% confidence interval runs from about 89% to 95%. A result just above the gate, 253 of 280, would leave a true rate between 86% and 93% possible. The gate therefore stays a rule on the observed rate, and two more checks stand behind it: a release is held if more than five cases that passed in the previous version fail, and the daily production sample is scored in the same way.

The 40 adversarial cases say even less by themselves: no leak in 40 is compatible with a true rate of up to about 7%. Confidentiality does not rest on them. It rests on the tools, which can read only the caller's orders whatever the model asks for; the cases test that this holds.

<a id="sec-tradeoffs"></a>

# Trade-offs and Sensitivity Points

- **Model size against latency and cost.** A larger model raised correctness by three points in an early run but missed the first-text budget at the load test's peak; the team kept the smallest model that met QS-01 and improved the prompt instead [3].
- **Context size is a sensitivity point** for QS-01, QS-05 and QS-06 together: more articles help rare questions and cost time and money on every call.
- **Fallback rate against correctness.** A stricter output validation raises correctness of what is shown and sends more requests to the generic fallback; QS-07's weekly valid-answer objective keeps the two in view.

Two tactics were considered and not adopted. A second model provider as an automatic fallback would have doubled the evaluation work and the data-processing agreements for a feature with a good non-AI fallback. Caching whole answers was rejected because an answer depends on the order's current state; only retrieval of help articles is cached.

<a id="sec-results"></a>

# Results

Before launch, correctness rose from 84 to 93 percent over four prompt versions, and citation validity stayed above 98 percent. The 40 adversarial cases produced no data from another customer, because the tools could only read the caller's orders. With the model provider blocked in pre-production, the fallback served every request within the deadline. The architecture rules rejected four generated changes during development: three called a repository from conversation code and one added an unapproved library; in each case the agent corrected the change from the rule's message [1].

The streaming test showed that customers saw nothing for up to two seconds on long answers while the model prepared the citation, so the first-text budget was added to QS-05 and the output format now streams the message before the source [3].

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.6: An order-support assistant built with specifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.2: Quality attributes of model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
3. DocForge software architecture examples (2026). *Order-support assistant case: illustrative assumptions (cases/order-assistant/assumptions.yaml)*.
