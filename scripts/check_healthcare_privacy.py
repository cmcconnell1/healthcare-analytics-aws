#!/usr/bin/env python3
"""
Healthcare Data Privacy Checker

This script scans files for potential healthcare data privacy issues including:
- PII patterns (SSN, DOB, names)
- Healthcare identifiers (MRN, Patient IDs)
- HIPAA-sensitive information
- Hardcoded credentials in healthcare contexts
"""

import re
import sys
import argparse
from pathlib import Path
from typing import List, Dict, Tuple
import json


class HealthcarePrivacyChecker:
    """Scanner for healthcare data privacy violations."""

    def __init__(self):
        self.patterns = {
            'ssn': {
                'pattern': r'\b\d{3}-?\d{2}-?\d{4}\b',
                'description': 'Social Security Number',
                'severity': 'HIGH'
            },
            'patient_id': {
                'pattern': r'(?i)(patient.?id|mrn|medical.?record.?number).{0,20}[:\s=].{0,10}[A-Z0-9]{6,15}',
                'description': 'Patient ID or Medical Record Number',
                'severity': 'HIGH'
            },
            'date_of_birth': {
                'pattern': r'(?i)(birth.?date|dob|date.?of.?birth).{0,20}[:\s=].{0,10}(19|20)\d{2}[-/](0[1-9]|1[0-2])[-/](0[1-9]|[12]\d|3[01])',
                'description': 'Date of Birth',
                'severity': 'MEDIUM'
            },
            'phone_number': {
                'pattern': r'\b\d{3}[-.]?\d{3}[-.]?\d{4}\b',
                'description': 'Phone Number',
                'severity': 'MEDIUM'
            },
            'email_address': {
                'pattern': r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b',
                'description': 'Email Address',
                'severity': 'LOW'
            },
            'healthcare_credentials': {
                'pattern': r'(?i)(hipaa|phi|ehr|emr).{0,20}(password|key|token|secret).{0,20}[:\s=].{0,10}[^\s]{8,}',
                'description': 'Healthcare system credentials',
                'severity': 'CRITICAL'
            },
            'npi_number': {
                'pattern': r'\b\d{10}\b',
                'description': 'Potential NPI (National Provider Identifier)',
                'severity': 'MEDIUM'
            }
        }

        # Files to exclude from scanning
        self.excluded_patterns = [
            r'\.git/',
            r'\.venv/',
            r'__pycache__/',
            r'\.pytest_cache/',
            r'node_modules/',
            r'htmlcov/',
            r'test.*mock',
            r'example',
            r'template'
        ]

        # Safe patterns that should be ignored
        self.safe_patterns = [
            r'000-00-0000',  # Placeholder SSN
            r'123-45-6789',  # Example SSN
            r'xxx-xx-xxxx',  # Masked SSN
            r'test@test\.com',  # Test email
            r'example\.com',  # Example domain
            r'localhost',  # Local development
            r'127\.0\.0\.1',  # Local IP
            r'placeholder',  # Placeholder text
            r'dummy',  # Dummy data
            r'fake',  # Fake data
            r'mock',  # Mock data
        ]

    def is_excluded_file(self, file_path: str) -> bool:
        """Check if file should be excluded from scanning."""
        for pattern in self.excluded_patterns:
            if re.search(pattern, file_path, re.IGNORECASE):
                return True
        return False

    def is_safe_content(self, content: str) -> bool:
        """Check if content matches safe patterns."""
        for pattern in self.safe_patterns:
            if re.search(pattern, content, re.IGNORECASE):
                return True
        return False

    def scan_file(self, file_path: Path) -> List[Dict]:
        """Scan a single file for privacy violations."""
        violations = []

        if self.is_excluded_file(str(file_path)):
            return violations

        try:
            with open(file_path, 'r', encoding='utf-8', errors='ignore') as f:
                content = f.read()

            for line_num, line in enumerate(content.splitlines(), 1):
                for pattern_name, pattern_info in self.patterns.items():
                    matches = re.finditer(pattern_info['pattern'], line)

                    for match in matches:
                        matched_text = match.group(0)

                        # Skip if it's a safe pattern
                        if self.is_safe_content(matched_text):
                            continue

                        violations.append({
                            'file': str(file_path),
                            'line': line_num,
                            'column': match.start() + 1,
                            'pattern': pattern_name,
                            'description': pattern_info['description'],
                            'severity': pattern_info['severity'],
                            'matched_text': matched_text[:50] + '...' if len(matched_text) > 50 else matched_text,
                            'line_content': line.strip()[:100] + '...' if len(line.strip()) > 100 else line.strip()
                        })

        except Exception as e:
            print(f"Error scanning {file_path}: {e}", file=sys.stderr)

        return violations

    def scan_files(self, file_paths: List[str]) -> List[Dict]:
        """Scan multiple files for privacy violations."""
        all_violations = []

        for file_path_str in file_paths:
            file_path = Path(file_path_str)
            if file_path.is_file():
                violations = self.scan_file(file_path)
                all_violations.extend(violations)

        return all_violations

    def format_report(self, violations: List[Dict]) -> str:
        """Format violations into a readable report."""
        if not violations:
            return "No healthcare privacy violations found."

        report = f"\nFound {len(violations)} potential healthcare privacy violations:\n\n"

        # Group by severity
        by_severity = {}
        for violation in violations:
            severity = violation['severity']
            if severity not in by_severity:
                by_severity[severity] = []
            by_severity[severity].append(violation)

        # Order by severity
        severity_order = ['CRITICAL', 'HIGH', 'MEDIUM', 'LOW']

        for severity in severity_order:
            if severity in by_severity:
                report += f"{severity} SEVERITY ({len(by_severity[severity])} issues):\n"

                for violation in by_severity[severity]:
                    report += f"  - {violation['file']}:{violation['line']}:{violation['column']}\n"
                    report += f"    {violation['description']}: {violation['matched_text']}\n"
                    report += f"    Context: {violation['line_content']}\n\n"

        report += "\nPlease review and ensure no actual healthcare data is exposed."
        report += "\nIf these are test/mock data, consider using clearly fake patterns."

        return report


def main():
    """Main function to run the healthcare privacy checker."""
    parser = argparse.ArgumentParser(description='Check files for healthcare data privacy violations')
    parser.add_argument('files', nargs='*', help='Files to check')
    parser.add_argument('--json', action='store_true', help='Output results as JSON')
    parser.add_argument('--fail-on-violations', action='store_true',
                       help='Exit with non-zero code if violations found')

    args = parser.parse_args()

    checker = HealthcarePrivacyChecker()
    violations = checker.scan_files(args.files)

    if args.json:
        print(json.dumps(violations, indent=2))
    else:
        print(checker.format_report(violations))

    if args.fail_on_violations and violations:
        # Only fail on CRITICAL and HIGH severity violations
        critical_violations = [v for v in violations if v['severity'] in ['CRITICAL', 'HIGH']]
        if critical_violations:
            sys.exit(1)

    sys.exit(0)


if __name__ == '__main__':
    main()