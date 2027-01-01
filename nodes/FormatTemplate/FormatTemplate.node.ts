/**
 * Format Template — field normalization (phone, text case, country code)
 *
 * @version 6.1.0
 * @module nodes/FormatTemplate
 *
 * @description
 * Rewrites in place the value of fields designated by their path, according
 * to one transformation type per row.
 *
 * This package supports typeVersion 6 only. Saved workflows are never upgraded
 * implicitly. See docs/MIGRATION-V5-V6.md before upgrading an older workflow.
 *
 * This file only **assembles** the description (ADR-0010): `fieldPath` and
 * `type`, then the parameters of each transformation
 * (`transforms/<type>/properties.ts`), then the node-level policies
 * (`engine/policies.ts`).
 *
 */

import type {
	IExecuteFunctions,
	INodeExecutionData,
	INodeProperties,
	INodeType,
	INodeTypeDescription,
} from 'n8n-workflow';

import { NodeOperationError } from 'n8n-workflow';

import { POLICY_PROPERTIES } from './engine/policies';
import { executeV6 } from './executeV6';
import { TRANSFORM_MODULES, transformRowProperties } from './transforms';

/** Rows of `fieldsToFormat.field` — the path, the type, then the parameters of each type. */
const fieldProperties: INodeProperties[] = [
	{
		displayName: 'Field Path',
		name: 'fieldPath',
		type: 'string',
		default: '',
		description:
			'Name of the property to format, in dot notation (e.g. "phone", "client.phone") — never its value',
		placeholder: 'e.g. phone',
		// A field dragged from the input panel is written as its path (`client.phone`), not as
		// `{{ $json.client.phone }}`, which would resolve to the value
		requiresDataPath: 'single',
		typeOptions: {
			expressionResultMemoize: true,
			listPropertyValues: 'keys',
			multipleValues: false,
		},
	},
	{
		displayName: 'Type',
		name: 'type',
		type: 'options',
		default: '',
		options: TRANSFORM_MODULES.map((module) => ({
			name: module.displayName,
			value: module.type,
			description: module.description,
		})),
	},
	...transformRowProperties(),
];

/**
 * The `formatTemplate` node.
 */
export class FormatTemplate implements INodeType {
	description: INodeTypeDescription = {
		displayName: 'Format Template',
		name: 'formatTemplate',
		icon: { light: 'file:FormatTemplate.svg', dark: 'file:FormatTemplate.dark.svg' },
		group: ['transform'],
		version: [6],
		defaultVersion: 6,
		description: 'Overwrite properties with formatted values',
		usableAsTool: true,
		defaults: {
			name: 'Format Template',
		},
		inputs: ['main'],
		outputs: ['main'],
		properties: [
			{
				displayName: 'Fields to Format',
				name: 'fieldsToFormat',
				placeholder: 'Add Field',
				type: 'fixedCollection',
				typeOptions: {
					multipleValues: true,
				},
				default: {},
				options: [
					{
						name: 'field',
						displayName: 'Field',
						values: fieldProperties,
					},
				],
			},
			...POLICY_PROPERTIES,
		],
	};

	/**
	 * n8n entry point.
	 *
	 * @returns Output items, per output
	 */
	async execute(this: IExecuteFunctions): Promise<INodeExecutionData[][]> {
		const node = this.getNode();
		if (node.typeVersion !== 6) {
			throw new NodeOperationError(
				node,
				'Format Template requires typeVersion 6. Migrate the workflow before running it.',
			);
		}
		return executeV6.call(this);
	}
}
